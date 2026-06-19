# How to Update the SaaS Services Notion Database

This guide explains how to download the **Entra ID → Notion Sync** tool and run it to refresh the **SaaS Services** Notion database with the latest license SKUs and enterprise apps from Microsoft Entra ID.

> You only need to do the **Setup** steps once. After that, updating the database is a single command.

---

## What this does

Each run pulls two things from Microsoft Entra ID and writes them into Notion:

- **License SKUs** — your Microsoft 365 subscriptions and seat counts
- **Enterprise Applications** — third-party SaaS apps integrated with Entra

Existing rows are **updated** (not duplicated), so you can run it as often as you like. A timestamped audit log of every run is saved under the `output/` folder.

---

## Prerequisites

- **Windows PowerShell 5.1+** or **PowerShell 7+**
- **Git** (to download the tool)
- Access to the Entra app credentials and the Notion integration token (ask IT if you don't have these)

---

## Setup (one time)

### 1. Download the tool

```powershell
git clone <repository-url> EntraToNotion
cd EntraToNotion
```

### 2. Install dependencies

```powershell
.\Install-Dependencies.ps1
```

### 3. Add your credentials

Copy the template and fill in your values:

```powershell
Copy-Item config\.env.example config\.env
```

Open `config\.env` and set:

| Variable | Where to get it |
|---|---|
| `ENTRA_TENANT_ID` | Entra ID → App registrations → your app |
| `ENTRA_CLIENT_ID` | Same app registration |
| `ENTRA_CLIENT_SECRET` | App registration → Certificates & secrets |
| `NOTION_TOKEN` | https://www.notion.so/my-integrations |
| `NOTION_DATABASE_ID` | The SaaS Services database (from its URL) |

> **Important:** `config\.env` holds secrets and is never committed to git. Don't share it.
>
> The Notion integration must be connected to the database: open the database → **•••** → **Connections** → add the integration.

---

## Update the database

From the project folder, run:

```powershell
.\Start-EntraSync.ps1
```

That's it — the tool authenticates, collects the data, and upserts every service into Notion. When it finishes you'll see:

```
Done! 229 services processed.
```

### First time? Use interactive sign-in

If app credentials aren't set up yet, sign in with your own browser instead:

```powershell
.\Start-EntraSync.ps1 -Interactive
```

---

## Useful options

| Command | What it does |
|---|---|
| `.\Start-EntraSync.ps1` | Full sync (licenses + apps → Notion) |
| `.\Start-EntraSync.ps1 -WhatIf` | Dry run — shows what would change, writes nothing |
| `.\Start-EntraSync.ps1 -SkipEnterpriseApps` | Sync licenses only |
| `.\Start-EntraSync.ps1 -SkipNotion -ExportCsv` | Export to a local CSV instead of Notion |

---

## Checking the result

- **In Notion:** open the **SaaS Services** database — rows will show the latest update time.
- **Audit log:** every run writes a log to `output\audit_<date>_<time>.log`. Open the newest one to see exactly what was created or updated, for example:

  ```
  [2026-06-18 15:34:30] [SUCCESS] Notion sync complete — 229 records processed
  [2026-06-18 15:34:30] [SUCCESS] Done! 229 services processed.
  ```

---

## Troubleshooting

| Problem | Fix |
|---|---|
| `Missing scopes` / consent error | Ask your Global Admin to grant admin consent, or use `-Interactive`. |
| Notion connection fails | Confirm `NOTION_TOKEN` is correct and the integration is connected to the database. |
| `Could not connect to Graph` | Double-check `ENTRA_TENANT_ID`, `ENTRA_CLIENT_ID`, and `ENTRA_CLIENT_SECRET` in `config\.env`. |
| Command not recognized | Make sure you're in the project folder and ran `.\Install-Dependencies.ps1` first. |
