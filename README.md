# Zoho Projects ↔ SilverBullet MD v3 ↔ Copilot Studio

Pure Space Lua library for **SilverBullet MD v3** that integrates **Zoho Projects (REST API v3)** via Self Client OAuth2 and triggers a **Microsoft Copilot Studio** agent through a **Power Automate** HTTP webhook.

## Features
- **One-click project dashboards:** Health badge (`On Track` / `At Risk` / `Delayed`), progress bar, KPI cards, milestone strip, and stoppers callout rendered from cache (never spams Zoho on page open).
- **Idempotent Markdown sync:** Updates only `<!-- ZOHO:START --> ... <!-- ZOHO:END -->` while preserving your customer notes and `## Stoppers & Notes`.
- **Self Client OAuth2:** Refresh-token-only flow with 1-hour access-token caching (`clientStore`) and a 10-refreshes/10-minute rate-limit guard.
- **Copilot Studio weekly trigger:** In-page button sends weekly completed tasks/milestones, stoppers, open issues, metrics, manual notes, and optional ad-hoc instructions to Power Automate (`Execute Agent` 202 async or `Execute Agent and Wait` 200 sync).

## Install in SilverBullet MD v3

Open **Library Manager** (`Library: Manager` → **Install**) and paste:

```text
github:Leptinox/zoho-silverbullet-integration@main/space/Library/ZohoProjects.md
```

*(Note: The repo must be **Public** for SilverBullet's Library Manager to fetch it without GitHub authentication.)*

See [docs/SETUP.md](docs/SETUP.md) for Zoho Self Client bootstrap, `Zoho: Configure`, and Power Automate / Copilot Studio setup.
