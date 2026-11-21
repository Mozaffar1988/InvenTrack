/* =====================================================================
   InvenTrack - 04 Reset sample data (optional tool)
   Deletes ALL users, master data and transactions from InvenTrackDB and
   restarts the ID counters, so 03_sample_data.sql can be loaded again.
   Keeps the reference data created by 01 (company settings, document
   types, roles, payment terms/modes, PO types, currencies).

       sqlcmd -S "localhost\MRR" -E -d InvenTrackDB -i 04_reset_sample_data.sql
       sqlcmd -S "localhost\MRR" -E -d InvenTrackDB -i 03_sample_data.sql

   WARNING: everything entered through the application is removed too.
   ===================================================================== */
SET NOCOUNT ON;
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF DB_NAME() <> N'InvenTrackDB'
BEGIN
    RAISERROR(N'Wrong database: connect to InvenTrackDB (sqlcmd -d InvenTrackDB). Nothing will be executed.', 16, 1);
    SET NOEXEC ON;
END
GO

SET XACT_ABORT ON;
BEGIN TRAN;

-- children before parents (foreign keys)
DELETE FROM dbo.StockTransaction;
DELETE FROM dbo.INV_StockAdjustmentDetail;
DELETE FROM dbo.INV_StockAdjustment;
DELETE FROM dbo.INV_PhysicalVerificationDetail;
DELETE FROM dbo.INV_PhysicalVerification;
DELETE FROM dbo.INV_StockTransferDetail;
DELETE FROM dbo.INV_StockTransfer;
DELETE FROM dbo.INV_StockIssueDetail;
DELETE FROM dbo.INV_StockIssue;
DELETE FROM dbo.GRNDetail;
DELETE FROM dbo.GRNMaster;
DELETE FROM dbo.PODetailRequisition;
DELETE FROM dbo.PODetail;
DELETE FROM dbo.POMaster;
DELETE FROM dbo.RequisitionDetail;
DELETE FROM dbo.Requisition;
DELETE FROM dbo.INV_WorkOrderMaterial;
DELETE FROM dbo.INV_WorkOrder;
DELETE FROM dbo.MST_DocumentNumber;
DELETE FROM dbo.MST_Machine;
DELETE FROM dbo.MST_ProductionLine;
DELETE FROM dbo.Item_Setup;
DELETE FROM dbo.Item_Category;
DELETE FROM dbo.Item_Unit;
DELETE FROM dbo.Supplier_Setup;
DELETE FROM dbo.ACC_Head;
DELETE FROM dbo.Warehouse_Setup;
DELETE FROM dbo.Buyer_Setup;
DELETE FROM dbo.Business_Setup;
DELETE FROM dbo.CompanyInfo;
DELETE FROM dbo.SEC_RolePermission;
DELETE FROM dbo.SEC_Menu;
DELETE FROM dbo.SEC_AuditLog;
DELETE FROM dbo.User_Setup;
DELETE FROM dbo.Company_Setup;

-- restart identity counters at 1 (only for tables that have used one)
DECLARE @t sysname, @sql nvarchar(400);
DECLARE c CURSOR LOCAL FAST_FORWARD FOR
    SELECT QUOTENAME(SCHEMA_NAME(t.schema_id)) + '.' + QUOTENAME(t.name)
    FROM sys.identity_columns ic
    JOIN sys.tables t ON t.object_id = ic.object_id
    WHERE ic.last_value IS NOT NULL
      AND t.name NOT IN ('SEC_Role', 'CMBL_POType', 'CMBL_PaymentMode', 'CMBL_PaymentTerm', 'tbl_Currency_Setup');
OPEN c;
FETCH NEXT FROM c INTO @t;
WHILE @@FETCH_STATUS = 0
BEGIN
    SET @sql = N'DBCC CHECKIDENT (''' + @t + N''', RESEED, 0) WITH NO_INFOMSGS;';
    EXEC sp_executesql @sql;
    FETCH NEXT FROM c INTO @t;
END
CLOSE c;
DEALLOCATE c;

COMMIT;
GO

PRINT N'04_reset_sample_data.sql completed. Run 03_sample_data.sql to load the demo data again.';
GO
