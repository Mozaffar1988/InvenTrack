/* =====================================================================
   InvenTrack - 03 Sample data (fully fictional)
   Run against InvenTrackDB only, after 01 and 02:
       sqlcmd -S "localhost\MRR" -E -d InvenTrackDB -i 03_sample_data.sql

   Demo logins (passwords are stored hashed):
       admin        / Admin@123   (Administrator)
       storekeeper  / Store@123   (Store Keeper - needed because a user
                                   cannot approve their own requisition)

   Dates are relative to the day you run this script, so the dashboard
   always shows recent activity. Flow covered:
       opening stock -> purchase requisition -> PO (+approval) -> GRN
       -> work order -> material requisition (+approval) -> stock issue
       -> stock transfer
   All names, phones and e-mails are invented (example.com / 01700-000xxx).
   ===================================================================== */
SET NOCOUNT ON;
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;   -- required: procedures use XML methods
GO

IF DB_NAME() <> N'InvenTrackDB'
BEGIN
    RAISERROR(N'Wrong database: connect to InvenTrackDB (sqlcmd -d InvenTrackDB). Nothing will be executed.', 16, 1);
    SET NOEXEC ON;
END
GO

IF EXISTS (SELECT 1 FROM dbo.Item_Setup) OR EXISTS (SELECT 1 FROM dbo.User_Setup)
BEGIN
    RAISERROR(N'Sample data is already loaded (items or users exist). Nothing will be executed.', 16, 1);
    SET NOEXEC ON;
END
GO

SET XACT_ABORT ON;
BEGIN TRAN;

DECLARE @today date = CAST(GETDATE() AS date);

-- document dates (procedure parameters cannot take expressions, so they live in variables)
DECLARE @pd1 datetime = DATEADD(DAY, -66, @today), @pd2 datetime = DATEADD(DAY, -40, @today),
        @pd3 datetime = DATEADD(DAY, -15, @today), @pd4 datetime = DATEADD(DAY, -3,  @today);
DECLARE @wod1 datetime = DATEADD(DAY, -25, @today), @wos1 datetime = DATEADD(DAY, -22, @today), @woe1 datetime = DATEADD(DAY, 5,  @today),
        @wod2 datetime = DATEADD(DAY, -2,  @today), @wos2 datetime = DATEADD(DAY, 3,   @today), @woe2 datetime = DATEADD(DAY, 12, @today);
DECLARE @mrd datetime = DATEADD(DAY, -21, @today), @isd datetime = DATEADD(DAY, -20, @today), @trd datetime = DATEADD(DAY, -8, @today);

/* ---------------------------------------------------------------------
   1. Organisation
   --------------------------------------------------------------------- */
SET IDENTITY_INSERT dbo.Company_Setup ON;
INSERT INTO dbo.Company_Setup (CompanyID, CompanyCode, CompanyName, Address, IsActive)
VALUES (1, 'DML', 'Demo Manufacturing Ltd.', 'Dhaka, Bangladesh', 1);
SET IDENTITY_INSERT dbo.Company_Setup OFF;

INSERT INTO dbo.CompanyInfo (CompanyID, Companyname, Address, Telephone, Email)
VALUES (1, 'Demo Manufacturing Ltd.', 'Dhaka, Bangladesh', NULL, NULL);

INSERT INTO dbo.Business_Setup (BusinessCode, BusinessName, ShortName, CompanyID, Address, IsActive)
VALUES ('MFG', 'Manufacturing Unit', 'MFG', 1, 'Dhaka, Bangladesh', 1);

INSERT INTO dbo.ACC_Head (HeadCode, HeadName, HeadType, IsControlAccount, CompanyID)
VALUES ('2100', 'Accounts Payable - Suppliers', 'Liability', 1, 1);

/* ---------------------------------------------------------------------
   2. Users (password set through USP_User_SetPassword = salted SHA-256)
   --------------------------------------------------------------------- */
DECLARE @admin int, @store int;

INSERT INTO dbo.User_Setup (UserName, Password, PasswordSalt, DomainID, Status, CompanyID, Login,
                            FullName, BusinessID, EmailAddress, UserCode, RoleID, IsBlocked)
VALUES ('admin', '-', '-', 1, 1, 1, 1, 'System Administrator', 1, 'admin@example.com', 'U0001',
        (SELECT RoleID FROM dbo.SEC_Role WHERE RoleName = 'Administrator'), 0);
SET @admin = SCOPE_IDENTITY();
EXEC dbo.USP_User_SetPassword @UserID = @admin, @Password = 'Admin@123';

INSERT INTO dbo.User_Setup (UserName, Password, PasswordSalt, DomainID, Status, CompanyID, Login,
                            FullName, BusinessID, EmailAddress, UserCode, RoleID, IsBlocked)
VALUES ('storekeeper', '-', '-', 1, 1, 1, 1, 'Demo Store Keeper', 1, 'store@example.com', 'U0002',
        (SELECT RoleID FROM dbo.SEC_Role WHERE RoleName = 'Store Keeper'), 0);
SET @store = SCOPE_IDENTITY();
EXEC dbo.USP_User_SetPassword @UserID = @store, @Password = 'Store@123';

/* ---------------------------------------------------------------------
   3. Master data
   --------------------------------------------------------------------- */
INSERT INTO dbo.Warehouse_Setup (WarehouseCode, WarehouseName, WarehouseType, Address, ContactPerson, MobileNo, CompanyID, Status, CreatedBy)
VALUES ('WH-RM', 'Raw Material Store',   'Raw Material',   'Building A, Ground Floor', 'Store In-charge A', '01700-000101', 1, 1, @admin),
       ('WH-FG', 'Finished Goods Store', 'Finished Goods', 'Building B, Ground Floor', 'Store In-charge B', '01700-000102', 1, 1, @admin),
       ('WH-GS', 'General Store',        'General',        'Building A, First Floor',  'Store In-charge C', '01700-000103', 1, 1, @admin);

DECLARE @whRM int = (SELECT ID FROM dbo.Warehouse_Setup WHERE WarehouseCode = 'WH-RM');
DECLARE @whFG int = (SELECT ID FROM dbo.Warehouse_Setup WHERE WarehouseCode = 'WH-FG');
DECLARE @whGS int = (SELECT ID FROM dbo.Warehouse_Setup WHERE WarehouseCode = 'WH-GS');

INSERT INTO dbo.Item_Unit (UnitName) VALUES ('KG'), ('PCS'), ('LTR');
DECLARE @KG int  = (SELECT Id FROM dbo.Item_Unit WHERE UnitName = 'KG');
DECLARE @PCS int = (SELECT Id FROM dbo.Item_Unit WHERE UnitName = 'PCS');
DECLARE @LTR int = (SELECT Id FROM dbo.Item_Unit WHERE UnitName = 'LTR');

INSERT INTO dbo.Item_Category (CategoryName, Status)
VALUES ('Raw Material', 1), ('Packaging Material', 1), ('Finished Goods', 1), ('Consumables', 1);
DECLARE @cRM int = (SELECT ID FROM dbo.Item_Category WHERE CategoryName = 'Raw Material');
DECLARE @cPK int = (SELECT ID FROM dbo.Item_Category WHERE CategoryName = 'Packaging Material');
DECLARE @cFG int = (SELECT ID FROM dbo.Item_Category WHERE CategoryName = 'Finished Goods');
DECLARE @cCS int = (SELECT ID FROM dbo.Item_Category WHERE CategoryName = 'Consumables');

-- OpeningStock column stays 0: opening balances are posted to the stock ledger below.
INSERT INTO dbo.Item_Setup (ItemCode, ItemName, CategoryID, UnitID, PurchaseRate, SalesRate,
                            MinimumStock, MaximumStock, ReOrderLevel, OpeningStock, StockType, Remarks, Status, CreatedBy)
VALUES ('RM-001', 'Raw Material A',      @cRM, @KG,  120.00,   0,  200, 5000,  500, 0, 'Stock', NULL, 1, @admin),
       ('RM-002', 'Raw Material B',      @cRM, @KG,   95.00,   0,  150, 4000,  400, 0, 'Stock', NULL, 1, @admin),
       ('RM-003', 'Resin Granules',      @cRM, @KG,  150.00,   0,  100, 3000,  300, 0, 'Stock', NULL, 1, @admin),
       ('RM-004', 'Colour Pigment',      @cRM, @KG,  640.00,   0,   20,  300,   50, 0, 'Stock', NULL, 1, @admin),
       ('PK-001', 'Packaging Film',      @cPK, @KG,  210.00,   0,   50, 1500,  150, 0, 'Stock', NULL, 1, @admin),
       ('PK-002', 'Carton Box Large',    @cPK, @PCS,  35.00,   0,  200, 5000,  500, 0, 'Stock', NULL, 1, @admin),
       ('PK-003', 'Label Roll',          @cPK, @PCS,  18.00,   0,  100, 2000,  250, 0, 'Stock', NULL, 1, @admin),
       ('FG-001', 'Finished Product X',  @cFG, @PCS,   0.00, 450,   50, 3000,  100, 0, 'Stock', NULL, 1, @admin),
       ('FG-002', 'Finished Product Y',  @cFG, @PCS,   0.00, 520,   50, 3000,  100, 0, 'Stock', NULL, 1, @admin),
       ('CS-001', 'Lubricant Oil',       @cCS, @LTR, 380.00,   0,   10,  200,   20, 0, 'Stock', NULL, 1, @admin),
       ('CS-002', 'Cleaning Solvent',    @cCS, @LTR, 160.00,   0,   10,  200,   25, 0, 'Stock', NULL, 1, @admin),
       ('CS-003', 'Safety Gloves',       @cCS, @PCS,  45.00,   0,   50,  800,  100, 0, 'Stock', NULL, 1, @admin);

DECLARE @iRMA int = (SELECT ID FROM dbo.Item_Setup WHERE ItemCode = 'RM-001');
DECLARE @iRMB int = (SELECT ID FROM dbo.Item_Setup WHERE ItemCode = 'RM-002');
DECLARE @iRES int = (SELECT ID FROM dbo.Item_Setup WHERE ItemCode = 'RM-003');
DECLARE @iPIG int = (SELECT ID FROM dbo.Item_Setup WHERE ItemCode = 'RM-004');
DECLARE @iFLM int = (SELECT ID FROM dbo.Item_Setup WHERE ItemCode = 'PK-001');
DECLARE @iCTN int = (SELECT ID FROM dbo.Item_Setup WHERE ItemCode = 'PK-002');
DECLARE @iLBL int = (SELECT ID FROM dbo.Item_Setup WHERE ItemCode = 'PK-003');
DECLARE @iFGX int = (SELECT ID FROM dbo.Item_Setup WHERE ItemCode = 'FG-001');
DECLARE @iFGY int = (SELECT ID FROM dbo.Item_Setup WHERE ItemCode = 'FG-002');
DECLARE @iLUB int = (SELECT ID FROM dbo.Item_Setup WHERE ItemCode = 'CS-001');
DECLARE @iSOL int = (SELECT ID FROM dbo.Item_Setup WHERE ItemCode = 'CS-002');
DECLARE @iGLV int = (SELECT ID FROM dbo.Item_Setup WHERE ItemCode = 'CS-003');

DECLARE @apHead bigint = (SELECT TOP 1 HeadID FROM dbo.ACC_Head);
INSERT INTO dbo.Supplier_Setup (SupplierCode, SupplierName, ContactPerson, MobileNo, EmailAddress, Address,
                                CompanyID, APHeadID, CreditLimit, OpeningBalance, IsActive, CreatedBy, Prefix)
VALUES ('SUP-001', 'Alpha Raw Materials Co.',   'Sales Desk A', '01700-000201', 'sales@alpha.example.com', 'Industrial Area, Gazipur',  1, @apHead, 500000, 0, 1, @admin, 'ARM'),
       ('SUP-002', 'Delta Packaging Supplies',  'Sales Desk D', '01700-000202', 'sales@delta.example.com', 'Tejgaon, Dhaka',            1, @apHead, 300000, 0, 1, @admin, 'DPS'),
       ('SUP-003', 'Sigma Industrial Traders',  'Sales Desk S', '01700-000203', 'sales@sigma.example.com', 'Nawabpur Road, Dhaka',      1, @apHead, 200000, 0, 1, @admin, 'SIT'),
       ('SUP-004', 'Omega Chemicals Ltd.',      'Sales Desk O', '01700-000204', 'sales@omega.example.com', 'Export Zone, Chattogram',   1, @apHead, 400000, 0, 1, @admin, 'OCL');

DECLARE @sAlpha bigint = (SELECT SupplierID FROM dbo.Supplier_Setup WHERE SupplierCode = 'SUP-001');
DECLARE @sDelta bigint = (SELECT SupplierID FROM dbo.Supplier_Setup WHERE SupplierCode = 'SUP-002');
DECLARE @sSigma bigint = (SELECT SupplierID FROM dbo.Supplier_Setup WHERE SupplierCode = 'SUP-003');
DECLARE @sOmega bigint = (SELECT SupplierID FROM dbo.Supplier_Setup WHERE SupplierCode = 'SUP-004');

INSERT INTO dbo.Buyer_Setup (Description, ContactPerson, Country, Address, Email, Prefix, Status, CreationDate)
VALUES ('Northwind Retail', 'Buyer Desk N', 'Bangladesh', 'Dhaka',     'orders@northwind.example.com', 'NWR', 1, GETDATE()),
       ('Contoso Traders',  'Buyer Desk C', 'Bangladesh', 'Chattogram','orders@contoso.example.com',   'CTT', 1, GETDATE());

INSERT INTO dbo.MST_ProductionLine (LineName, Description, IsActive)
VALUES ('Line 1 - Mixing & Moulding', 'Primary processing line', 1),
       ('Line 2 - Packing',           'Final packing line',      1);
DECLARE @line1 int = (SELECT LineID FROM dbo.MST_ProductionLine WHERE LineName LIKE 'Line 1%');
DECLARE @line2 int = (SELECT LineID FROM dbo.MST_ProductionLine WHERE LineName LIKE 'Line 2%');

INSERT INTO dbo.MST_Machine (MachineCode, MachineName, LineID, CapacityPerHour, IsActive)
VALUES ('M-01', 'Mixer Unit 1',     @line1, 250, 1),
       ('M-02', 'Moulding Press 1', @line1, 120, 1),
       ('M-03', 'Packing Machine 1',@line2, 300, 1);

/* ---------------------------------------------------------------------
   4. Opening stock (ledger document type 26)
   --------------------------------------------------------------------- */
DECLARE @openDate datetime = DATEADD(DAY, -90, @today);

INSERT INTO dbo.StockTransaction (DocumentTypeID, DocumentNo, TransactionDate, DocumentDate, ItemID, UnitID,
                                  WarehouseID, Rate, TransactionQty, Status, CompanyID, BusinessID, CreatedBy, CreationDate)
SELECT 26, 1, @openDate, @openDate, i.ID, i.UnitID, x.WH, i.PurchaseRate, x.Qty, 1, 1, 1, @admin, GETDATE()
FROM (VALUES (@iRMA, @whRM, 1800), (@iRMB, @whRM, 900), (@iRES, @whRM, 600), (@iPIG, @whRM, 40),
             (@iFLM, @whRM, 300),  (@iCTN, @whRM, 1200), (@iLBL, @whRM, 180),
             (@iLUB, @whGS, 60),   (@iSOL, @whGS, 18),  (@iGLV, @whGS, 400)) x(ItemID, WH, Qty)
JOIN dbo.Item_Setup i ON i.ID = x.ItemID;

-- finished goods brought forward
INSERT INTO dbo.StockTransaction (DocumentTypeID, DocumentNo, TransactionDate, DocumentDate, ItemID, UnitID,
                                  WarehouseID, Rate, TransactionQty, Status, CompanyID, BusinessID, CreatedBy, CreationDate)
VALUES (26, 1, @openDate, @openDate, @iFGX, @PCS, @whFG, 310, 240, 1, 1, 1, @admin, GETDATE()),
       (26, 1, @openDate, @openDate, @iFGY, @PCS, @whFG, 360, 75,  1, 1, 1, @admin, GETDATE());

/* ---------------------------------------------------------------------
   5. Purchase requisitions (Requisition -> PO)
   --------------------------------------------------------------------- */
DECLARE @r1 bigint, @r2 bigint, @r3 bigint, @r4 bigint;
DECLARE @d1 datetime = DATEADD(DAY, -70, @today), @d2 datetime = DATEADD(DAY, -45, @today),
        @d3 datetime = DATEADD(DAY, -20, @today), @d4 datetime = DATEADD(DAY, -4,  @today);

INSERT INTO dbo.Requisition (ReqNo, ReqDate, WarehouseID, Remarks, Status, CreationDate, CreatedBy, CompanyID)
VALUES ('REQ-' + FORMAT(@d1, 'yyyyMMdd') + '-001', @d1, @whRM, 'Monthly raw material requirement', 'Pending', @d1, @store, 1);
SET @r1 = SCOPE_IDENTITY();
INSERT INTO dbo.Requisition (ReqNo, ReqDate, WarehouseID, Remarks, Status, CreationDate, CreatedBy, CompanyID)
VALUES ('REQ-' + FORMAT(@d2, 'yyyyMMdd') + '-001', @d2, @whRM, 'Packaging materials for next batch', 'Pending', @d2, @store, 1);
SET @r2 = SCOPE_IDENTITY();
INSERT INTO dbo.Requisition (ReqNo, ReqDate, WarehouseID, Remarks, Status, CreationDate, CreatedBy, CompanyID)
VALUES ('REQ-' + FORMAT(@d3, 'yyyyMMdd') + '-001', @d3, @whGS, 'Consumables for maintenance', 'Pending', @d3, @store, 1);
SET @r3 = SCOPE_IDENTITY();
INSERT INTO dbo.Requisition (ReqNo, ReqDate, WarehouseID, Remarks, Status, CreationDate, CreatedBy, CompanyID)
VALUES ('REQ-' + FORMAT(@d4, 'yyyyMMdd') + '-001', @d4, @whRM, 'Pigment and labels running low', 'Pending', @d4, @store, 1);
SET @r4 = SCOPE_IDENTITY();

INSERT INTO dbo.RequisitionDetail (ReqID, ItemID, UnitID, Quantity, Remarks, IssuedQty)
VALUES (@r1, @iRMA, @KG, 1000, NULL, 0),
       (@r1, @iRES, @KG,  400, NULL, 0),
       (@r2, @iFLM, @KG,  200, NULL, 0),
       (@r2, @iCTN, @PCS, 1500, NULL, 0),
       (@r3, @iLUB, @LTR,  40, NULL, 0),
       (@r3, @iSOL, @LTR,  30, NULL, 0),
       (@r4, @iPIG, @KG,   60, NULL, 0),
       (@r4, @iLBL, @PCS, 600, NULL, 0);

/* ---------------------------------------------------------------------
   6. Purchase orders through SP_PO_Save (same as the PO screen)
   --------------------------------------------------------------------- */
DECLARE @ret TABLE (ID bigint);
DECLARE @po1 bigint, @po2 bigint, @po3 bigint, @po4 bigint, @xml xml;
DECLARE @bdt bigint = (SELECT ID FROM dbo.tbl_Currency_Setup WHERE ShortName = 'BDT');
DECLARE @net30 int = (SELECT PTID FROM dbo.CMBL_PaymentTerm WHERE PTDescription = 'Net 30 Days');
DECLARE @bank int  = (SELECT PMID FROM dbo.CMBL_PaymentMode WHERE PMDescription = 'Bank Transfer');
DECLARE @local int = (SELECT PoTypeId FROM dbo.CMBL_POType WHERE Name = 'Local');

-- PO 1: Raw Material A + Resin from Alpha (will be approved and fully received)
SET @xml = (SELECT d.ReqID, d.ID AS ReqDetailID, d.ItemID, d.UnitID, d.Quantity AS POQty,
                   i.PurchaseRate AS Rate, d.Quantity * i.PurchaseRate AS Amount
            FROM dbo.RequisitionDetail d JOIN dbo.Item_Setup i ON i.ID = d.ItemID
            WHERE d.ReqID = @r1 FOR XML PATH('Row'), ROOT('NewDataSet'), TYPE);
DELETE @ret;
DECLARE @pono varchar(50) = 'PO-' + FORMAT(DATEADD(DAY, -66, @today), 'yyyyMMdd') + '-001';
INSERT INTO @ret EXEC dbo.SP_PO_Save @PONo = @pono, @PODate = @pd1, @SupplierID = @sAlpha,
     @CurrencyID = @bdt, @PaymentTermID = @net30, @PaymentModeID = @bank, @POTypeID = @local,
     @Remarks = 'Against monthly raw material requisition', @CreatedBy = @admin, @XmlData = @xml;
SELECT @po1 = ID FROM @ret;

-- PO 2: Packaging from Delta (approved, partly received)
SET @xml = (SELECT d.ReqID, d.ID AS ReqDetailID, d.ItemID, d.UnitID, d.Quantity AS POQty,
                   i.PurchaseRate AS Rate, d.Quantity * i.PurchaseRate AS Amount
            FROM dbo.RequisitionDetail d JOIN dbo.Item_Setup i ON i.ID = d.ItemID
            WHERE d.ReqID = @r2 FOR XML PATH('Row'), ROOT('NewDataSet'), TYPE);
DELETE @ret;
SET @pono = 'PO-' + FORMAT(DATEADD(DAY, -40, @today), 'yyyyMMdd') + '-001';
INSERT INTO @ret EXEC dbo.SP_PO_Save @PONo = @pono, @PODate = @pd2, @SupplierID = @sDelta,
     @CurrencyID = @bdt, @PaymentTermID = @net30, @PaymentModeID = @bank, @POTypeID = @local,
     @Remarks = 'Packaging for next production batch', @CreatedBy = @admin, @XmlData = @xml;
SELECT @po2 = ID FROM @ret;

-- PO 3: Consumables from Sigma (waiting for approval)
SET @xml = (SELECT d.ReqID, d.ID AS ReqDetailID, d.ItemID, d.UnitID, d.Quantity AS POQty,
                   i.PurchaseRate AS Rate, d.Quantity * i.PurchaseRate AS Amount
            FROM dbo.RequisitionDetail d JOIN dbo.Item_Setup i ON i.ID = d.ItemID
            WHERE d.ReqID = @r3 FOR XML PATH('Row'), ROOT('NewDataSet'), TYPE);
DELETE @ret;
SET @pono = 'PO-' + FORMAT(DATEADD(DAY, -15, @today), 'yyyyMMdd') + '-001';
INSERT INTO @ret EXEC dbo.SP_PO_Save @PONo = @pono, @PODate = @pd3, @SupplierID = @sSigma,
     @CurrencyID = @bdt, @PaymentTermID = @net30, @PaymentModeID = @bank, @POTypeID = @local,
     @Remarks = 'Maintenance consumables', @CreatedBy = @store, @XmlData = @xml;
SELECT @po3 = ID FROM @ret;

-- PO 4: half of the pigment from Omega (rejected - price too high; requisition stays open)
SET @xml = (SELECT d.ReqID, d.ID AS ReqDetailID, d.ItemID, d.UnitID, CAST(30 AS decimal(18,4)) AS POQty,
                   CAST(720 AS decimal(18,4)) AS Rate, CAST(30 * 720 AS decimal(18,4)) AS Amount
            FROM dbo.RequisitionDetail d
            WHERE d.ReqID = @r4 AND d.ItemID = @iPIG FOR XML PATH('Row'), ROOT('NewDataSet'), TYPE);
DELETE @ret;
SET @pono = 'PO-' + FORMAT(DATEADD(DAY, -3, @today), 'yyyyMMdd') + '-001';
INSERT INTO @ret EXEC dbo.SP_PO_Save @PONo = @pono, @PODate = @pd4, @SupplierID = @sOmega,
     @CurrencyID = @bdt, @PaymentTermID = @net30, @PaymentModeID = @bank, @POTypeID = @local,
     @Remarks = 'Urgent pigment', @CreatedBy = @store, @XmlData = @xml;
SELECT @po4 = ID FROM @ret;

UPDATE dbo.POMaster SET CreationDate = PODate, WarehouseID = @whRM, CompanyID = 1 WHERE POID IN (@po1, @po2, @po4);
UPDATE dbo.POMaster SET CreationDate = PODate, WarehouseID = @whGS, CompanyID = 1 WHERE POID = @po3;
UPDATE m SET TotalAmount = (SELECT SUM(Amount) FROM dbo.PODetail d WHERE d.POID = m.POID)
FROM dbo.POMaster m WHERE m.POID IN (@po1, @po2, @po3, @po4);

EXEC dbo.USP_PO_UpdateStatus @POID = @po1, @Status = 'Approved', @ApprovedBy = @admin, @Remarks = 'Approved';
EXEC dbo.USP_PO_UpdateStatus @POID = @po2, @Status = 'Approved', @ApprovedBy = @admin, @Remarks = 'Approved';
EXEC dbo.USP_PO_UpdateStatus @POID = @po4, @Status = 'Rejected', @ApprovedBy = @admin, @Remarks = 'Rate above budget, re-quote required';
UPDATE dbo.POMaster SET ApprovalDate = DATEADD(DAY, 2, PODate) WHERE POID IN (@po1, @po2, @po4);

/* ---------------------------------------------------------------------
   7. Goods receipts through USP_GRN_Save (same as the GRN screen)
   --------------------------------------------------------------------- */
DECLARE @g1 bigint, @g2 bigint, @g3 bigint;
DECLARE @gd1 datetime = DATEADD(DAY, -58, @today), @gd2 datetime = DATEADD(DAY, -30, @today),
        @gd3 datetime = DATEADD(DAY, -12, @today);

-- GRN 1: PO 1 received in full
SET @xml = (
    SELECT 'GRN-' + FORMAT(@gd1, 'yyyyMMdd') + '-001' AS '@GRNNo', @gd1 AS '@GRNDate', @po1 AS '@POID',
           @sAlpha AS '@SupplierID', 'DM-TA-11-0001' AS '@VehicleNo', 'CH-1001' AS '@ChallanNo', 'INV-A-501' AS '@InvoiceNo',
           'Received in good condition' AS '@Remarks', @whRM AS '@WarehouseID', @store AS '@CreatedBy',
           1 AS '@CompanyID', 1 AS '@BusinessID',
           (SELECT d.PODetailID AS '@PODetailID', d.ItemID AS '@ItemID', d.UnitID AS '@UnitID', d.POQty AS '@POQty',
                   0 AS '@PreviousReceivedQty', d.POQty AS '@ReceiveQty', d.Rate AS '@Rate', d.POQty * d.Rate AS '@Amount',
                   'LOT-A1' AS '@LotNo', 'B-' + CAST(d.PODetailID AS varchar(10)) AS '@BatchNo'
            FROM dbo.PODetail d WHERE d.POID = @po1 FOR XML PATH('Detail'), TYPE)
    FOR XML PATH('Master'), ROOT('Root'), TYPE);
DELETE @ret;
INSERT INTO @ret EXEC dbo.USP_GRN_Save @XML = @xml;
SELECT @g1 = ID FROM @ret;

-- GRN 2: PO 2, first part (film in full, half of the cartons)
SET @xml = (
    SELECT 'GRN-' + FORMAT(@gd2, 'yyyyMMdd') + '-001' AS '@GRNNo', @gd2 AS '@GRNDate', @po2 AS '@POID',
           @sDelta AS '@SupplierID', 'DM-MA-22-0002' AS '@VehicleNo', 'CH-2001' AS '@ChallanNo', 'INV-D-118' AS '@InvoiceNo',
           'First delivery' AS '@Remarks', @whRM AS '@WarehouseID', @store AS '@CreatedBy',
           1 AS '@CompanyID', 1 AS '@BusinessID',
           (SELECT d.PODetailID AS '@PODetailID', d.ItemID AS '@ItemID', d.UnitID AS '@UnitID', d.POQty AS '@POQty',
                   0 AS '@PreviousReceivedQty',
                   CASE WHEN d.ItemID = @iCTN THEN d.POQty / 2 ELSE d.POQty END AS '@ReceiveQty', d.Rate AS '@Rate',
                   CASE WHEN d.ItemID = @iCTN THEN d.POQty / 2 ELSE d.POQty END * d.Rate AS '@Amount',
                   'LOT-D1' AS '@LotNo', 'B-' + CAST(d.PODetailID AS varchar(10)) AS '@BatchNo'
            FROM dbo.PODetail d WHERE d.POID = @po2 FOR XML PATH('Detail'), TYPE)
    FOR XML PATH('Master'), ROOT('Root'), TYPE);
DELETE @ret;
INSERT INTO @ret EXEC dbo.USP_GRN_Save @XML = @xml;
SELECT @g2 = ID FROM @ret;

-- GRN 3: PO 2, second part of the cartons (PO still has 250 PCS open)
SET @xml = (
    SELECT 'GRN-' + FORMAT(@gd3, 'yyyyMMdd') + '-001' AS '@GRNNo', @gd3 AS '@GRNDate', @po2 AS '@POID',
           @sDelta AS '@SupplierID', 'DM-MA-22-0002' AS '@VehicleNo', 'CH-2002' AS '@ChallanNo', 'INV-D-131' AS '@InvoiceNo',
           'Second delivery' AS '@Remarks', @whRM AS '@WarehouseID', @store AS '@CreatedBy',
           1 AS '@CompanyID', 1 AS '@BusinessID',
           (SELECT d.PODetailID AS '@PODetailID', d.ItemID AS '@ItemID', d.UnitID AS '@UnitID', d.POQty AS '@POQty',
                   d.POQty / 2 AS '@PreviousReceivedQty', CAST(500 AS decimal(18,4)) AS '@ReceiveQty', d.Rate AS '@Rate',
                   500 * d.Rate AS '@Amount', 'LOT-D2' AS '@LotNo', 'B-' + CAST(d.PODetailID AS varchar(10)) + '-2' AS '@BatchNo'
            FROM dbo.PODetail d WHERE d.POID = @po2 AND d.ItemID = @iCTN FOR XML PATH('Detail'), TYPE)
    FOR XML PATH('Master'), ROOT('Root'), TYPE);
DELETE @ret;
INSERT INTO @ret EXEC dbo.USP_GRN_Save @XML = @xml;
SELECT @g3 = ID FROM @ret;

-- USP_GRN_Save stamps the ledger with today's date; align it with the GRN date for a readable ledger.
UPDATE st SET TransactionDate = g.GRNDate, DocumentDate = g.GRNDate, CreationDate = g.GRNDate
FROM dbo.StockTransaction st JOIN dbo.GRNMaster g ON g.GRNID = st.DocumentNo
WHERE st.DocumentTypeID = 22;
UPDATE dbo.GRNMaster SET CreationDate = GRNDate;
UPDATE dbo.GRNMaster SET Status = 'Approved', ApprovedBy = @admin, ApprovalDate = DATEADD(DAY, 1, GRNDate) WHERE GRNID IN (@g1, @g2);

/* ---------------------------------------------------------------------
   8. Production: work order -> material requisition -> approval -> issue
   --------------------------------------------------------------------- */
DECLARE @lines dbo.INV_LineType, @wo1 bigint, @wo2 bigint, @mr1 bigint, @iss1 bigint, @tr1 bigint;

-- Work order 1: Finished Product X (in progress after the issue)
INSERT INTO @lines (ItemID, UnitID, Qty, Rate, Remarks, RefID)
VALUES (@iRMA, @KG, 600, NULL, NULL, NULL), (@iRES, @KG, 250, NULL, NULL, NULL),
       (@iPIG, @KG, 12, NULL, NULL, NULL),  (@iFLM, @KG, 80,  NULL, NULL, NULL),
       (@iCTN, @PCS, 500, NULL, NULL, NULL);
EXEC dbo.USP_INV_WO_Save @WorkOrderID = 0, @WODate = @wod1,
     @ProductName = 'Finished Product X - Batch 01', @LineID = @line1, @PlannedQty = 500,
     @StartDate = @wos1, @EndDate = @woe1,
     @Status = 'Released', @Remarks = 'Customer order NWR-01', @UserID = @admin, @CompanyID = 1,
     @Lines = @lines, @NewID = @wo1 OUTPUT;

-- Work order 2: Finished Product Y (planned only)
DELETE @lines;
INSERT INTO @lines (ItemID, UnitID, Qty, Rate, Remarks, RefID)
VALUES (@iRMB, @KG, 400, NULL, NULL, NULL), (@iPIG, @KG, 8, NULL, NULL, NULL),
       (@iCTN, @PCS, 300, NULL, NULL, NULL), (@iLBL, @PCS, 300, NULL, NULL, NULL);
EXEC dbo.USP_INV_WO_Save @WorkOrderID = 0, @WODate = @wod2,
     @ProductName = 'Finished Product Y - Batch 01', @LineID = @line1, @PlannedQty = 300,
     @StartDate = @wos2, @EndDate = @woe2,
     @Status = 'Planned', @Remarks = 'Customer order CTT-07', @UserID = @admin, @CompanyID = 1,
     @Lines = @lines, @NewID = @wo2 OUTPUT;

-- Material requisition for WO 1, raised by the store keeper ...
DELETE @lines;
INSERT INTO @lines (ItemID, UnitID, Qty, Rate, Remarks, RefID)
VALUES (@iRMA, @KG, 600, NULL, NULL, NULL), (@iRES, @KG, 250, NULL, NULL, NULL),
       (@iPIG, @KG, 12, NULL, NULL, NULL),  (@iFLM, @KG, 80,  NULL, NULL, NULL),
       (@iCTN, @PCS, 500, NULL, NULL, NULL);
EXEC dbo.USP_INV_MR_Save @ReqID = 0, @ReqDate = @mrd, @WarehouseID = @whRM,
     @WorkOrderID = @wo1, @Remarks = 'Materials for Finished Product X batch 01',
     @UserID = @store, @CompanyID = 1, @Lines = @lines, @NewID = @mr1 OUTPUT;

-- ... approved by the administrator ...
EXEC dbo.USP_INV_MR_Approve @ReqID = @mr1, @Action = 'Approved', @UserID = @admin, @Remarks = 'OK to issue';

-- ... and issued from the Raw Material Store (cartons only partly, so the MR stays "Partially Issued")
DELETE @lines;
INSERT INTO @lines (ItemID, UnitID, Qty, Rate, Remarks, RefID)
SELECT d.ItemID, d.UnitID, CASE WHEN d.ItemID = @iCTN THEN 300 ELSE d.Quantity END, NULL, NULL, d.ID
FROM dbo.RequisitionDetail d WHERE d.ReqID = @mr1;
EXEC dbo.USP_INV_Issue_Save @IssueDate = @isd, @WarehouseID = @whRM, @ReqID = @mr1,
     @WorkOrderID = @wo1, @IssuedTo = 'Line 1 Supervisor', @Remarks = 'Issued for batch 01',
     @UserID = @store, @CompanyID = 1, @Lines = @lines, @NewID = @iss1 OUTPUT;

/* ---------------------------------------------------------------------
   9. Store transfer: gloves from General Store to Raw Material Store
   --------------------------------------------------------------------- */
DELETE @lines;
INSERT INTO @lines (ItemID, UnitID, Qty, Rate, Remarks, RefID) VALUES (@iGLV, @PCS, 50, NULL, 'For shop floor', NULL);
EXEC dbo.USP_INV_Transfer_Save @TransferDate = @trd, @FromWarehouseID = @whGS, @ToWarehouseID = @whRM,
     @Remarks = 'Safety gloves for production staff', @UserID = @store, @CompanyID = 1, @Lines = @lines, @NewID = @tr1 OUTPUT;

-- Align ledger dates of the INV documents with their document dates
UPDATE st SET TransactionDate = i.IssueDate, CreationDate = i.IssueDate
FROM dbo.StockTransaction st JOIN dbo.INV_StockIssue i ON i.IssueID = st.DocumentNo WHERE st.DocumentTypeID = 23;
UPDATE st SET TransactionDate = t.TransferDate, CreationDate = t.TransferDate
FROM dbo.StockTransaction st JOIN dbo.INV_StockTransfer t ON t.TransferID = st.DocumentNo WHERE st.DocumentTypeID = 24;

COMMIT;
GO

/* ---------------------------------------------------------------------
   Summary
   --------------------------------------------------------------------- */
SELECT 'Users' AS [Data], COUNT(*) AS [Rows] FROM dbo.User_Setup
UNION ALL SELECT 'Warehouses', COUNT(*) FROM dbo.Warehouse_Setup
UNION ALL SELECT 'Items', COUNT(*) FROM dbo.Item_Setup
UNION ALL SELECT 'Suppliers', COUNT(*) FROM dbo.Supplier_Setup
UNION ALL SELECT 'Requisitions', COUNT(*) FROM dbo.Requisition
UNION ALL SELECT 'Purchase orders', COUNT(*) FROM dbo.POMaster
UNION ALL SELECT 'GRNs', COUNT(*) FROM dbo.GRNMaster
UNION ALL SELECT 'Work orders', COUNT(*) FROM dbo.INV_WorkOrder
UNION ALL SELECT 'Stock issues', COUNT(*) FROM dbo.INV_StockIssue
UNION ALL SELECT 'Ledger rows', COUNT(*) FROM dbo.StockTransaction;
GO

PRINT N'03_sample_data.sql completed.';
GO
