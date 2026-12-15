# Setup Guide — Zoho Projects ↔ SilverBullet MD v3 ↔ Copilot Studio

## 1. Create a Zoho Self Client & Bootstrap Your Refresh Token (One-Time)

1. Open the Zoho API Console for your region (e.g., `https://api-console.zoho.com` or `.eu` / `.in`).
2. Click **Add Client → Self Client** and copy your **Client ID** and **Client Secret**.
3. Open the **Generate Code** tab on your Self Client:
   - **Scope:**
     ```
     ZohoProjects.portals.READ,ZohoProjects.projects.READ,ZohoProjects.tasks.READ,ZohoProjects.milestones.READ,ZohoProjects.bugs.READ
     ```
   - **Time Duration:** `10 minutes`
   - **Scope Description:** `SilverBullet project sync`
4. Click **Create** and copy the one-time **Grant Token**.
5. Exchange it **once** using the bootstrap script (requires `bash`, `curl`, and either `jq` or `python3`):
   ```bash
   ./scripts/zoho-self-client-bootstrap.sh \
     --dc com \
     --client-id "1000.XXXX" \
     --client-secret "YOUR_SECRET" \
     --grant-token "1000.GRANT_CODE"
   ```
6. Copy the printed **Refresh Token** and **Portal ID**.

> **Self Client limits:** Zoho allows up to **20 active refresh tokens** per Self Client and **10 access-token refreshes per 10 minutes**. The SilverBullet modules cache your 1-hour access token in `clientStore` (5-minute safety margin) and enforce a client-side rate-limit guard so you never hit either limit.

---

## 2. Install into Your SilverBullet MD v3 Space

**Option A — Install via Library Manager (Recommended):**
Open the Command Palette (`Cmd/Ctrl+K`) → **`Library: Manager`** → **Install**, and paste:
```text
github:Leptinox/zoho-silverbullet-integration@main/space/Library/ZohoProjects.md
```
*(Optional: copy `space/Templates/CustomerProject.md` into `<your-space>/Templates/CustomerProject.md`, though `Zoho: Create Customer Project` works even without it.)*

**Option B — Manual copy:**
- `space/Library/ZohoProjects/*.md` → `<your-space>/Library/ZohoProjects/`
- `space/Templates/CustomerProject.md` → `<your-space>/Templates/CustomerProject.md`

Reload SilverBullet (`System: Reload` or refresh the browser tab).

Then open the Command Palette (`Cmd/Ctrl+K`) and run **`Zoho: Configure`**:
- Enter your Zoho data center (`com`, `eu`, `in`, etc.), Client ID, Client Secret, Refresh Token, Default Portal ID, project folder (default `Customers`), weekly window (`iso` Mon–Sun or `rolling7`), and your Power Automate HTTP trigger URL + optional `X-Webhook-Secret`.
- All credentials are stored per-browser in SilverBullet's `clientStore`, never in Markdown files.

Optional non-secret overrides can also be set in your `CONFIG` page:
```space-lua
config.set("zoho", {
  windowMode = "iso",
  projectFolder = "Customers",
  askInstructions = true,
})
```

---

## 3. Configure Power Automate → Copilot Studio

1. In **Power Automate**, create an **Instant cloud flow** with the trigger **"When an HTTP request is received"**.
2. Click **Use sample payload to generate schema** (or paste `copilot/trigger-payload.schema.json` directly into **Request Body JSON Schema**).
3. *(Recommended)* Add a **Condition** checking `triggerOutputs()?['headers']?['X-Webhook-Secret']` equals your configured secret; return HTTP `401` if it doesn't match.
4. Add the **Microsoft Copilot Studio** connector action:
   - **Async mode (recommended for multi-step agents):** Add **`Execute Agent`**, pass the weekly fields (`customer`, `project`, `completedThisWeek`, `stoppers`, `openIssues`, `milestones`, `metrics`, `agentInstructions`), and add an HTTP **Response** action returning status **`202`** with body `{ "status": "accepted", "summary": "Agent triggered" }`.
   - **Sync mode (writes agent reply into SilverBullet):** Add **`Execute Agent and Wait`**, and return HTTP **`200`** with body `{ "summary": "<agent response>" }`.
5. Save the flow, copy the generated **HTTP POST URL**, and paste it into `Zoho: Configure`.

> If your Copilot Studio agent uses a native Autonomous Agent **"When an HTTP request is received"** trigger in its Triggers tab, paste its HTTP POST URL into `Zoho: Configure`—the JSON contract is identical.

---

## 4. Daily Workflow

- **New customer project:** Run `Zoho: Create Customer Project`, enter the customer name and optional Zoho Project ID.
- **Existing customer page:** Open the page and run `Zoho: Link Project ID` (auto-adds frontmatter, buttons, dashboard, and sync markers, then syncs).
- **Refresh live data:** Click **Sync Zoho** (or run `Zoho: Sync Current Project`). Only the `<!-- ZOHO:START --> ... <!-- ZOHO:END -->` block is rewritten; your `## Stoppers & Notes` and other notes remain untouched.
- **Trigger Copilot Studio:** Add any manual blockers under `## Stoppers & Notes`, then click **Send Weekly Update to Copilot**. The run result is appended to `## Copilot Dispatch Log`.
