---
tags: meta/library
name: Library/ZohoProjects
version: "2.0.2"
files:
  - ZohoProjects/Config.md
  - ZohoProjects/Auth.md
  - ZohoProjects/Api.md
  - ZohoProjects/Analytics.md
  - ZohoProjects/Renderer.md
  - ZohoProjects/Copilot.md
  - ZohoProjects/Commands.md
---

# Zoho Projects for SilverBullet MD v3

Pure Space Lua integration that links customer pages to **Zoho Projects (REST API v3)** using Self Client OAuth2, renders a live project health dashboard + searchable Markdown snapshot (milestones, weekly completions, tasks, issues), and dispatches weekly briefs to **Power Automate → Microsoft Copilot Studio**.

## Quick Start

1. Run `Zoho: Configure` from the Command Palette (`Cmd/Ctrl+K`).
2. Add `zoho_project_id` (and optionally `zoho_portal_id`) to a customer project page's frontmatter.
3. Click **Sync Zoho** to populate the page, and **Send Weekly Update to Copilot** to trigger your agent.
