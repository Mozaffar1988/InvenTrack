# Inventory and Production Management System

**InvenTrack** is a web application for a small manufacturing company. It covers the
full flow from asking for materials to putting them into production:

```
Requisition  ->  Purchase Order (+ approval)  ->  Goods Receipt (GRN)  ->  Stock
                                                                            |
Work Order  ->  Material Requisition (+ approval)  ->  Stock Issue  <-------+
```

Every stock movement is written to one stock ledger, so stock balances, valuation and
reports always agree.

Developed as a PGDIT academic group project. The company name, logo and contact
details are **not hard-coded**: an administrator sets them on the *Company Settings*
page and they appear on every screen, printout and export.

---

## Features

**Procurement**
- Purchase requisitions with item lines and warehouse
- Purchase orders created from open requisition lines, with supplier, currency,
  payment term and payment mode
- PO approval / rejection (rejected quantity goes back to the requisition)
- Goods Receive Note (GRN) against approved POs, with lot and batch numbers and
  over-receipt protection
- Printable requisition, PO and GRN documents

**Production and store**
- Work orders (production planning) with planned materials
- Material requisitions linked to work orders, with approval
  (a user cannot approve their own requisition)
- Stock issue against approved requisitions, with stock availability check
- Stock transfer between warehouses
- Stock adjustment and physical verification (stock count)

**Reports and dashboards**
- Main dashboard: work waiting at each step, period totals, 12-month trend,
  PO status, top suppliers, stock position
- Inventory dashboard: stock value by warehouse, low-stock alerts, recent movements
- Stock ledger, stock summary, stock valuation, low stock / reorder report
- PO report and requisition report with Excel export

**Administration**
- Company Settings: name, short name, address, phone, e-mail, website,
  currency and logo upload (Administrator only)
- Master data: items, categories, units, warehouses, suppliers, buyers
- Users with roles; passwords are stored as salted SHA-256 hashes

---

## Technologies

| Layer        | Technology                                       |
|--------------|--------------------------------------------------|
| Web framework| ASP.NET MVC 5.2.7                                |
| Runtime      | .NET Framework 4.8                               |
| Language     | C#                                               |
| Views        | Razor (`.cshtml`)                                |
| UI           | Bootstrap 3, AdminLTE 2 template, jQuery         |
| Database     | Microsoft SQL Server (2016 or later)             |
| Data access  | ADO.NET (`SqlConnection`) and stored procedures  |
| Hosting (dev)| IIS Express from Visual Studio                   |

---

## Project structure

```
InvenTrack/
├── InvenTrack.sln                 Visual Studio solution
├── DB_Scripts/                    Database setup, run in this order
│   ├── 00_create_database.sql     creates InvenTrackDB
│   ├── 01_create_schema.sql       tables, keys, indexes, views, reference data
│   ├── 02_stored_procedures.sql   stored procedures and functions
│   ├── 03_sample_data.sql         fictional demo data and demo users
│   ├── 04_reset_sample_data.sql   optional: wipe data so 03 can be loaded again
│   └── old/                       archived scripts (reference only)
├── packages/                      NuGet packages (restored by Visual Studio)
└── InvenTrack/                    the web application
    ├── Controllers/               MVC controllers
    ├── Models/                    view models and data classes
    ├── Services/                  CompanySettingsService (cached branding)
    ├── Views/                     Razor views (Shared/_Layout, _PrintHeader ...)
    ├── Content/                   CSS, images, uploads/ (company logo)
    ├── Scripts/                   page JavaScript
    └── Web.config                 connection string
```

---

## Setup (step by step)

### 1. Requirements

- Windows 10 or 11
- **Visual Studio 2019 or 2022** with the *ASP.NET and web development* workload
  (includes .NET Framework 4.8 and IIS Express)
- **SQL Server** 2016 or later (Express edition is fine) and SQL Server Management
  Studio (SSMS) or the `sqlcmd` tool

### 2. Create the database

Run the scripts in `DB_Scripts` **in order**. Replace `localhost\MRR` with your own
SQL Server instance name (for example `localhost\SQLEXPRESS` or just `localhost`).

**Option A - sqlcmd (Command Prompt, run inside the `DB_Scripts` folder)**

```
sqlcmd -S "localhost\MRR" -E -i 00_create_database.sql
sqlcmd -S "localhost\MRR" -E -d InvenTrackDB -i 01_create_schema.sql
sqlcmd -S "localhost\MRR" -E -d InvenTrackDB -i 02_stored_procedures.sql
sqlcmd -S "localhost\MRR" -E -d InvenTrackDB -i 03_sample_data.sql
```

**Option B - SSMS**

1. Open `00_create_database.sql` and press **Execute**.
2. Select **InvenTrackDB** in the database drop-down, then open and execute
   `01_create_schema.sql`, `02_stored_procedures.sql` and `03_sample_data.sql`
   one after another.

Scripts 01-04 refuse to run if the current database is not `InvenTrackDB`, so they
cannot damage another database by accident.

### 3. Update the connection string

Open `InvenTrack/Web.config` and set **Data Source** to your SQL Server instance:

```xml
<add name="InvenTrackConnection"
     connectionString="Data Source=localhost\MRR;Initial Catalog=InvenTrackDB;Integrated Security=True;MultipleActiveResultSets=True"
     providerName="System.Data.SqlClient" />
```

`Integrated Security=True` signs in with your Windows account, so no password is
stored in the project. Make sure your Windows user can access the database.

### 4. Run in Visual Studio

1. Open **`InvenTrack.sln`**.
2. If Visual Studio asks, allow it to **restore NuGet packages**
   (or right-click the solution > *Restore NuGet Packages*).
3. Press **F5** (or *Debug > Start Debugging*). The site opens in your browser
   on IIS Express and shows the login page.

### 5. Sign in

| Username      | Password    | Role          |
|---------------|-------------|---------------|
| `admin`       | `Admin@123` | Administrator |
| `storekeeper` | `Store@123` | Store Keeper  |

The second user exists because a requisition cannot be approved by the person
who created it. **Change these passwords before using the system for real data.**

### 6. Set your company details

Sign in as `admin` and open **Administration > Company Settings**. Enter the company
name, contact details and currency, and upload a logo (PNG/JPG/GIF, max 2 MB).
Changes appear immediately on all pages, printouts and Excel exports.

---

## Resetting the demo data

```
sqlcmd -S "localhost\MRR" -E -d InvenTrackDB -i 04_reset_sample_data.sql
sqlcmd -S "localhost\MRR" -E -d InvenTrackDB -i 03_sample_data.sql
```

This removes **everything** entered through the application (users, items,
transactions) and loads the demo data again. Sample dates are relative to the day
you run the script, so the dashboards always show recent activity.

---

## Credits

The user interface is built on the open-source
[AdminLTE](https://adminlte.io) template (MIT License, see `LICENSE`).
All company names, people, phone numbers and e-mail addresses in the demo data are
fictional.
