# Zoho Projects ↔ SilverBullet MD v3 ↔ Copilot Studio Integration Plan

## 1. Confirmed Architecture Decisions

### A. Pure Space Lua in SilverBullet MD v3 (Best Approach)
**Verdict: Pure Space Lua is the best approach** for this use case.
- **Why:** Zero external servers/containers to deploy or maintain; installation is copying a single `Library/ZohoProjects/` folder and template into your SilverBullet v3 space. SilverBullet v3's `net.proxyFetch` handles CORS-free HTTP calls to both Zoho and Power Automate, `widget.new` + `space-style` render rich interactive dashboards and buttons, and `clientStore` keeps secrets out of Markdown/Git.
- **Only reason to ever add a backend proxy later:** If you want automatic scheduled background syncs while SilverBullet is closed, or shared cross-device credential storage without running `Zoho: Configure` once per browser.

### B. Zoho Self Client OAuth2 (Best Approach)
**Verdict: Self Client is the best auth flow** for a single-user SilverBullet integration (no redirect URI or callback server needed).
- **Mandatory Guardrails:**
  1. **Token caching:** Cache `access_token` + `expires_at` (minus 300s safety buffer) in `clientStore` to stay well under Zoho's **10 refreshes / 10 minutes** rate limit.
  2. **20 active refresh token cap:** Provide a one-time CLI bootstrap script (`scripts/zoho-self-client-bootstrap.sh`) to exchange the Grant Token once for a permanent `refresh_token`. Space Lua only ever uses `grant_type=refresh_token`.
  3. **Configurable Data Center:** Support `.com`, `.eu`, `.in`, `.com.au`, `.jp`, etc. for `accounts.zoho.<dc>` and `projectsapi.zoho.<dc>`.

### C. In-Page Button → Power Automate HTTP Trigger → Copilot Studio Agent (Best Approach)
**Verdict: Triggering a Power Automate HTTP webhook that calls Copilot Studio's `Execute Agent` / `Execute Agent and Wait` action is the cleanest and most reliable pattern.**
- **Why it beats direct Direct Line / M365 Agents SDK calls from Lua:** SilverBullet makes a single `POST` via `net.proxyFetch`; Power Automate handles Microsoft environment authentication natively without fragile multi-step token + conversation polling in browser Lua.
- **Two Power Automate Execution Modes Supported Out-of-the-Box:**
  1. **Async (`Execute Agent` → HTTP `202 Accepted`):** Best if your Copilot Studio agent runs slow multi-step actions (Teams posts, SharePoint updates, email drafts). SilverBullet logs the dispatch immediately without timing out.
  2. **Sync (`Execute Agent and Wait` → HTTP `200 OK` with `{ summary, status, runId }`):** Best if you want the agent's generated summary written straight back into the page's `## Copilot Dispatch Log`.
  - *(Note: If your agent is a Copilot Studio Autonomous Agent with a native "When an HTTP request is received" trigger in its Triggers tab, it uses the exact same Power Automate HTTP webhook contract under the hood — zero code changes required.)*

---

## 2. SilverBullet MD v3 API Compatibility Rules (CRITICAL)

All Space Lua code **must** follow SilverBullet MD v3 conventions:
1. **Strict `camelCase` APIs only** — never use legacy `snake_case` syscalls (they throw `calling nil as a function` in v3):
   - `editor.getCurrentPage()`, `editor.getText()`, `editor.setText(text)`, `editor.flashNotification(msg, type)`, `editor.prompt(msg, default)`, `editor.navigate(page)`
   - `space.readPage(name)`, `space.writePage(name, text)`, `space.pageExists(name)`
   - `net.proxyFetch(url, options)` — in v3, `res.ok` accurately reflects the remote server's 2xx HTTP status. **Never** use deprecated `http.request`.
   - `clientStore.get(key)`, `clientStore.set(key, value)`
   - `config.get(key)`
   - `command.define { name = "...", description = "...", run = function() ... end }`
   - `widget.new { html = ..., markdown = ..., display = "block" | "inline", cssClasses = {...}, events = { click = function() ... end } }`
2. **Reliable Interactive Buttons via Individual Inline `widget.new` Components:**
   - Rather than relying on DOM event target inspection inside one giant HTML block, expose dedicated button widgets:
     - `${zoho.syncButton()}` → triggers `zoho.syncCurrentPage()`
     - `${zoho.copilotButton()}` → triggers `zoho.triggerCopilot()`
     - `${zoho.linkButton()}` → triggers `zoho.linkProjectToCurrentPage()`
   - Plus `${zoho.dashboard()}` for the block HTML visualization card (renders instantly from cached snapshot in `clientStore` so page opens never spam Zoho APIs).
3. **Safe JSON interop:** Provide small helper wrappers `zoho.jsonEncode(tbl)` and `zoho.jsonDecode(str)` that prefer SilverBullet's built-in `json.encode`/`json.decode` when present and fall back cleanly to `js.window.JSON.stringify` / `js.window.JSON.parse`.

---

## 3. Customer Project Page Layout & Lifecycle

### YAML Frontmatter
```yaml
---
tags:
  - customer-project
  - zoho-project
customer: "Acme Corp"
zoho_project_id: "12345600000012345"
zoho_portal_id: "" # optional override of global default
zoho_last_sync: ""
---
```

### Page Body Structure
```markdown
# Acme Corp — Project Overview

${zoho.syncButton()} ${zoho.copilotButton()} ${zoho.linkButton()}

${zoho.dashboard()}

<!-- ZOHO:START -->
*(Click **Sync Zoho** to populate tasks, milestones, and issues.)*
<!-- ZOHO:END -->

## Stoppers & Notes
- Add manual customer blockers, escalations, or context here. These bullets are automatically included when triggering Copilot Studio.

## Copilot Dispatch Log
```

### Safe Idempotent Sync
- Syncing parses frontmatter for `zoho_project_id` (and optional `zoho_portal_id` / `customer`), fetches Zoho Projects v3 data, saves normalized analytics + raw summary to `clientStore` keyed by project ID, updates `zoho_last_sync` in frontmatter, and replaces **only** the content between `<!-- ZOHO:START -->` and `<!-- ZOHO:END -->`.
- All sections outside those markers (`## Stoppers & Notes`, meeting logs, custom notes, `## Copilot Dispatch Log`) are strictly preserved.

---

## 4. Zoho Projects REST API v3 Data & Weekly Analytics

### Required Self Client Scopes
```
ZohoProjects.portals.READ,ZohoProjects.projects.READ,ZohoProjects.tasks.READ,ZohoProjects.milestones.READ,ZohoProjects.bugs.READ
```

### Endpoints (with `page` & `per_page` pagination, `Authorization: Bearer <token>`)
1. `GET /api/v3/portal/{portal_id}/projects/{project_id}`
2. `GET /api/v3/portal/{portal_id}/projects/{project_id}/milestones`
3. `GET /api/v3/portal/{portal_id}/projects/{project_id}/tasks`
4. `GET /api/v3/portal/{portal_id}/projects/{project_id}/bugs`

*(Handle Zoho v3 response variations defensively — e.g. arrays nested under `tasks` / `milestones` / `bugs` / `issues` or top-level arrays, ISO-8601 dates, and both `status.name` / `status.is_closed_type` / string status fields.)*

### Analytics Derived
- **Current Week Window:** Configurable ISO week (`Mon 00:00` → `Sun 23:59`, default) or rolling 7 days.
- **Completed This Week:** Tasks & milestones closed/completed within the active week window.
- **Stoppers / Risks:**
  - Overdue open tasks (`end_date < today` and not completed)
  - Blocked / On-Hold / High-or-Urgent priority open tasks (configurable status/keyword list)
  - Open issues with High / Critical / Showstopper severity
  - Manual notes parsed from `## Stoppers & Notes` on the current SilverBullet page
- **Project Health Badge:**
  - `Delayed`: any delayed/missed milestone OR `>= 3` overdue tasks OR any Critical/Showstopper open issue
  - `At Risk`: any overdue task OR any High-severity open issue OR blocked tasks OR non-empty manual stoppers
  - `On Track`: otherwise

---

## 5. Copilot Studio Webhook Contract (`copilot/trigger-payload.schema.json`)

Outbound `POST` via `net.proxyFetch` to `copilot_webhook_url` with headers:
- `Content-Type: application/json`
- `X-Webhook-Secret: <optional configured secret>`

Payload fields:
- `schemaVersion`: `"1.0"`
- `triggeredAt`: ISO-8601 timestamp
- `weekWindow`: `{ start, end, mode }`
- `customer`, `pageName`
- `project`: `{ id, portalId, name, status, health, percentComplete, startDate, endDate, owner, url }`
- `completedThisWeek`: `{ tasks: [...], milestones: [...] }`
- `stoppers`: `{ overdueTasks: [...], blockedTasks: [...], criticalIssues: [...], manualNotes: "..." }`
- `openIssues`: `[...]`
- `milestones`: `{ completed: [...], upcoming: [...], delayed: [...] }`
- `metrics`: `{ tasksTotal, tasksCompleted, tasksOpen, tasksOverdue, completedThisWeekCount, issuesOpen, criticalIssuesCount, milestonesCompleted, milestonesTotal }`
- `agentInstructions`: optional ad-hoc instruction entered via `editor.prompt` when clicking the button

---

## 6. Repository Deliverables to Implement

Create all files under `/home/juan/Documents/programming/projects/Zoho-Integration`:

1. `scripts/zoho-self-client-bootstrap.sh` — Executable bash script (using `curl` + `jq` or python3 fallback) to exchange a one-time Self Client Grant Token for a permanent Refresh Token and list Portal IDs for the chosen Zoho data center.
2. `space/Library/ZohoProjects/Config.md` — Space Lua config defaults, `clientStore` credential getter/setter, and `Zoho: Configure` interactive setup wizard + `Zoho: Clear Cached Token`.
3. `space/Library/ZohoProjects/Auth.md` — Self Client token refresh (`grant_type=refresh_token`), `clientStore` 1-hour access-token cache with 5-minute buffer, and 10-refreshes-per-10-min client-side rate-limit guard.
4. `space/Library/ZohoProjects/Api.md` — Zoho Projects v3 paginated API client (`getProject`, `getMilestones`, `getTasks`, `getIssues`, `fetchProjectBundle`) with defensive response normalization and clear error messages.
5. `space/Library/ZohoProjects/Analytics.md` — Pure Lua analytics & date helpers (ISO week window, completed-this-week filter, overdue/blocker/critical-issue stopper detector, health calculator, frontmatter parser/updater, `## Stoppers & Notes` extractor, idempotent `<!-- ZOHO:START -->...<!-- ZOHO:END -->` block patcher).
6. `space/Library/ZohoProjects/Renderer.md` — `space-style` CSS + `widget.new` interactive dashboard (`zoho.dashboard()`), action buttons (`zoho.syncButton()`, `zoho.copilotButton()`, `zoho.linkButton()`), and searchable Markdown snapshot renderer.
7. `space/Library/ZohoProjects/Copilot.md` — Payload builder, `net.proxyFetch` webhook dispatcher (handling both `200` sync and `202` async responses), and `## Copilot Dispatch Log` updater.
8. `space/Library/ZohoProjects/Commands.md` — Registers `Zoho: Configure`, `Zoho: Create Customer Project`, `Zoho: Link Project ID`, `Zoho: Sync Current Project`, `Zoho: Trigger Copilot Studio Agent`, and `Zoho: Clear Cache`.
9. `space/Templates/CustomerProject.md` — Ready-to-use SilverBullet v3 customer project template.
10. `copilot/trigger-payload.schema.json` & `copilot/sample-payload.json` — Ready-to-paste JSON Schema for Power Automate's **"When an HTTP request is received"** trigger + sample test payload.
11. `docs/SETUP.md` — Complete step-by-step setup guide covering Zoho API Console Self Client, running the bootstrap script, installing the `Library/ZohoProjects` pages into SilverBullet v3, configuring Power Automate (`Execute Agent` vs `Execute Agent and Wait`) + Copilot Studio, and troubleshooting.
12. `tests/` — Automated verification test suite runnable locally (Lua or Node test harness validating the Lua analytics/date/markdown/frontmatter/payload logic and JSON schema compliance against sample Zoho v3 payloads, plus bash syntax check for the bootstrap script).
