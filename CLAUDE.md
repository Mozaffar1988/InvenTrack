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
- User Setup (`UserSetupController`) is Administrator-only too (same `OnActionExecuting` check).
  Inventory MR screens and procedures only accept `ReqNo LIKE 'MR-%'`.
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
  (except `HomeController`, which checks itself). Use its `UserID` / `CompanyID` /
  `BusinessID` (int) and the inherited `connectionString`; do not redeclare them.

## Error handling, dates, XML (keep these patterns)

- **Never show `ex.Message` to users.** Use `ErrorHelper.Friendly(ex, "save the ...")`
  (`Services/ErrorHelper.cs`): stored-procedure messages (`THROW 50001` / RAISERROR,
  number >= 50000) and `UserInputException` pass through; anything technical is
  logged to `App_Data/Logs/errors-yyyyMMdd.log` (+ Trace) and replaced by plain text.
  Business-rule validation belongs in the procedure as `THROW 50001, 'message', 1`.
- Unhandled exceptions: `LogAndHandleErrorAttribute` (global filter) logs them;
  `customErrors="RemoteOnly"` shows `Views/Shared/Error.cshtml` to remote users and
  the full error on the developer's own PC. `Application_Error` logs non-MVC errors.
- **Dates:** standard display formats are `dd-MMM-yyyy` and `dd-MMM-yyyy HH:mm`
  (`Extensions/DateFormat.cs`: `ToDisplayDate()`, `ToDisplayDateTime()`,
  `DateFormat.ToDisplayAuto(dbValue)`). Never render a `DateTime` raw. In Razor, a
  call split over two lines must be wrapped in `@( ... )`, otherwise the second line
  is printed as text. Empty date inputs bind to `DateTime.MinValue`: check
  `DateFormat.IsUnset()` before sending dates to SQL.
- Culture is fixed to `en-US` in `Web.config` (`<globalization>`). Numbers written
  into XML for procedures use `CultureInfo.InvariantCulture`.
- **FOR XML results:** SQL Server omits NULL attributes. Read them with
  `node.Attr("Name")` (`Extensions/XmlExtensions.cs`), never
  `node.Attributes["Name"].Value`. An empty result (`XmlExtensions.LoadOrNull`
  returns null) means "not found" -> `HttpNotFound(...)`.
- Document numbers (REQ-/PO-/GRN-) are generated on the server when saving, not
  taken from the posted form.
- **Anti-forgery:** every POST form has `@Html.AntiForgeryToken()` +
  `[ValidateAntiForgeryToken]`. JSON AJAX posts send the token in the
  `RequestVerificationToken` header and use `[ValidateJsonAntiForgeryToken]`.
- jQuery (2.1.4, local) is loaded in the layout `<head>`, so inline page scripts can
  use `$`. Do not add jQuery / jQuery UI from a CDN; use the local bundles
  (`~/AdminLTE/plugins/jquery-ui/js`), the app must work offline.
- `SP_PO_Save` links each PO line to its own requisition line (MERGE ... OUTPUT) and
  checks the open balance; `USP_GRN_Save` accepts only approved POs and takes item,
  unit, PO qty and rate from the PO line (not from the browser).
- Database regression tests: `DB_Scripts/tests/T*.sql` (each runs in a transaction and
  rolls back; run them after changing procedures).
