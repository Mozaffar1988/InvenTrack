# CLAUDE.md

Guidance for Claude Code when working in this repository.

## What this is

**InvenTrack** - Inventory and Production Management System (PGDIT academic group
project). Requisition -> Purchase Order -> GRN -> Stock, plus Work Order -> Material
Requisition -> Stock Issue, transfers, adjustments, stock ledger and reports.

## Framework (do not upgrade)

- **ASP.NET MVC 5.2.7 on .NET Framework 4.8**, C#, Razor views. This is *not*
  ASP.NET Core: there is `Global.asax`, `Web.config`, `App_Start/`, `packages.config`.
  Do not add `Startup.cs`, `IActionResult`, tag helpers or `appsettings.json`.
- Old-style (non-SDK) `.csproj`: every new `.cs` file needs a `<Compile Include>` and
  every new view / CSS / JS / image needs a `<Content Include>` in
  `InvenTrack/InvenTrack.csproj`, or it is not built / published.
- UI: Bootstrap 3 + AdminLTE 2 + jQuery. Theme overrides in
  `InvenTrack/Content/app-theme.css`.
- Data access: plain ADO.NET (`SqlConnection`, `SqlCommand`) and stored procedures.
  No Entity Framework.

## Build and run

```
msbuild InvenTrack.sln /p:Configuration=Debug /p:MvcBuildViews=true
```
MSBuild: `C:\Program Files\Microsoft Visual Studio\2022\Community\MSBuild\Current\Bin\MSBuild.exe`.
`MvcBuildViews=true` also compiles the Razor views - use it to catch view errors.
Run with IIS Express (F5 in Visual Studio). Default route: `Home/Login`; the
dashboard is `Home/DashboardV1`. Controller URLs need the action name
(`/CompanySettings/Index`, not `/CompanySettings`).

Demo logins (from `DB_Scripts/03_sample_data.sql`): `admin` / `Admin@123`,
`storekeeper` / `Store@123`.

## Database

- **Instance:** `localhost\MRR` (Windows Authentication: `sqlcmd -S "localhost\MRR" -E`)
- **Database:** `InvenTrackDB`
- **Connection string name:** `InvenTrackConnection` in `InvenTrack/Web.config`
  (`Integrated Security=True`, no password in the project)
- Setup scripts in `DB_Scripts/`, run in order: `00` (create DB, against master),
  then `01_create_schema.sql`, `02_stored_procedures.sql`, `03_sample_data.sql`
  with `-d InvenTrackDB`. `04_reset_sample_data.sql` wipes data so 03 can be reloaded.
- Scripts must keep `SET QUOTED_IDENTIFIER ON` at the top: procedures use XML
  methods and save that setting when created.
- `02_stored_procedures.sql` uses `CREATE OR ALTER` and is safe to re-run.
  Any schema or procedure change must be made in these scripts (not only in the
  live database), so the database can be recreated on any PC.

## DATABASE SAFETY RULES (mandatory)

- You may create and write **only** to the database **`InvenTrackDB`**.
- **Never** run `INSERT`, `UPDATE`, `DELETE`, `ALTER`, `DROP`, or `TRUNCATE` on any
  other database on the server (including the original company database).
- Every `sqlcmd` command that writes must include **`-d InvenTrackDB`**
  (the only exception is the single `CREATE DATABASE` in `00_create_database.sql`).
- If `InvenTrackDB` already exists when asked to create it, **stop and ask** - do not
  drop it.
- Save every SQL you run against the database as a numbered script in `DB_Scripts/`.

## Conventions worth knowing

- **Company branding is dynamic.** Never hard-code a company name, address, phone,
  e-mail or logo. Use `InvenTrack.Services.CompanySettingsService.Current`
  (cached in `HttpRuntime.Cache`; `Save()` refreshes it). Printed documents and
  reports use the shared partial `Views/Shared/_PrintHeader.cshtml`
  (`new ViewDataDictionary { { "PrintOnly", true } }` for on-screen pages).
- Company Settings page (`CompanySettingsController`) is Administrator-only
  (`BaseController.IsAdmin`, from `Session["RoleName"]`). Logos go to
  `Content/uploads/` (PNG/JPG/GIF, max 2 MB, validated as real images); that
  folder's `web.config` serves files as static content only.
- **Passwords:** `User_Setup.Password` = SHA-256 hex of (`PasswordSalt` + password),
  computed in SQL Server (`HASHBYTES('SHA2_256', ...)`). Login check:
  `Login_ValidateUser`; set a password: `USP_User_SetPassword`.
- **Stock ledger:** `StockTransaction`, `+qty` = IN, `-qty` = OUT.
  `DocumentTypeID`: 22 GRN, 23 Issue, 24 Transfer, 25 Adjustment, 26 Opening.
  `Item_Setup.OpeningStock` stays 0; opening balances are ledger rows (type 26).
- Purchase requisitions (`REQ-...`) and material requisitions (`MR-...`) share the
  `Requisition` table. Purchasing screens exclude `ReqNo LIKE 'MR-%'`, and quantity
  on rejected POs is not counted as ordered.
- `BaseController` redirects to login when `Session["UserID"]` is empty
  (except `HomeController`, which checks itself).
