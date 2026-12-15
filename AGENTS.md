# Zoho-Integration Project Rules

## Library Versioning (Required)

Whenever you modify any file under `space/Library/ZohoProjects/` (or `space/Library/ZohoProjects.md`):

1. **Bump `version` in `space/Library/ZohoProjects.md`** using SemVer:
   - **Patch** (`x.y.Z`) for bug fixes and internal hardening.
   - **Minor** (`x.Y.0`) for new backwards-compatible features or settings.
   - **Major** (`X.0.0`) for breaking changes to frontmatter, commands, or webhook payload schema.
2. Keep the `files:` list in `space/Library/ZohoProjects.md` in sync if modules are added, renamed, or removed.

## Space Lua Conventions

- Never use `query` as a local variable or parameter name (reserved keyword in SilverBullet Space Lua).
- Never apply `#` directly to tables decoded from JSON or returned by `net.proxyFetch` / `clientStore` (plain JS objects throw `attempt to get length of a table value` in Space Lua). Use `zoho.len(t)` and `zoho.isArray(t)` instead.

## Verification

Before finishing any code change, run:

```bash
python3 tests/verify.py
```
