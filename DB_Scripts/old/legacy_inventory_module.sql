/* ============================================================================
   INVENTORY MODULE  -  tables, types, functions, stored procedures
   ARCHIVED - superseded by DB_Scripts/01_create_schema.sql and 02_stored_procedures.sql (kept for reference only, do not run)
   Script is IDEMPOTENT - safe to run many times (additive only).
   Ledger   : existing dbo.StockTransaction (+qty = IN, -qty = OUT)
   DocType  : 22 GRN, 23 Stock Issue, 24 Stock Transfer, 25 Adjustment, 26 Opening
   ============================================================================ */
SET NOCOUNT ON;
GO

/* ---------- 0. Document types ---------- */
IF NOT EXISTS (SELECT 1 FROM DocumentType WHERE DocumentTypeID = 23)
    INSERT INTO DocumentType (DocumentTypeID, DocumentTypeName, ShortName) VALUES (23, 'Stock Issue', 'SI');
IF NOT EXISTS (SELECT 1 FROM DocumentType WHERE DocumentTypeID = 24)
    INSERT INTO DocumentType (DocumentTypeID, DocumentTypeName, ShortName) VALUES (24, 'Stock Transfer', 'ST');
IF NOT EXISTS (SELECT 1 FROM DocumentType WHERE DocumentTypeID = 25)
    INSERT INTO DocumentType (DocumentTypeID, DocumentTypeName, ShortName) VALUES (25, 'Stock Adjustment', 'SA');
GO

/* ---------- 1. Work Order / Production Planning ---------- */
IF OBJECT_ID('dbo.INV_WorkOrder') IS NULL
CREATE TABLE dbo.INV_WorkOrder
(
    WorkOrderID   bigint IDENTITY(1,1) PRIMARY KEY,
    WONo          varchar(50)   NOT NULL,
    WODate        datetime      NOT NULL,
    ProductName   varchar(300)  NOT NULL,
    LineID        int           NULL,          -- MST_ProductionLine
    PlannedQty    decimal(18,4) NOT NULL DEFAULT 0,
    StartDate     datetime      NULL,
    EndDate       datetime      NULL,
    Status        varchar(30)   NOT NULL DEFAULT 'Planned', -- Planned/Released/InProgress/Completed/Cancelled
    Remarks       varchar(500)  NULL,
    CompanyID     bigint        NULL,
    CreatedBy     int           NULL,
    CreationDate  datetime      NOT NULL DEFAULT GETDATE(),
    ModifiedBy    int           NULL,
    ModifiedDate  datetime      NULL,
    CONSTRAINT UQ_INV_WorkOrder_WONo UNIQUE (WONo)
);
GO
IF OBJECT_ID('dbo.INV_WorkOrderMaterial') IS NULL
CREATE TABLE dbo.INV_WorkOrderMaterial
(
    ID          bigint IDENTITY(1,1) PRIMARY KEY,
    WorkOrderID bigint        NOT NULL REFERENCES dbo.INV_WorkOrder(WorkOrderID),
    ItemID      int           NOT NULL,
    UnitID      int           NOT NULL,
    PlannedQty  decimal(18,4) NOT NULL,
    IssuedQty   decimal(18,4) NOT NULL DEFAULT 0,
    Remarks     varchar(300)  NULL
);
GO

/* ---------- 2. Material Requisition: extra columns on existing tables ---------- */
IF COL_LENGTH('dbo.Requisition','WorkOrderID')      IS NULL ALTER TABLE dbo.Requisition ADD WorkOrderID bigint NULL;
IF COL_LENGTH('dbo.Requisition','ApprovedBy')       IS NULL ALTER TABLE dbo.Requisition ADD ApprovedBy int NULL;
IF COL_LENGTH('dbo.Requisition','ApprovalDate')     IS NULL ALTER TABLE dbo.Requisition ADD ApprovalDate datetime NULL;
IF COL_LENGTH('dbo.Requisition','ApprovalRemarks')  IS NULL ALTER TABLE dbo.Requisition ADD ApprovalRemarks varchar(500) NULL;
IF COL_LENGTH('dbo.Requisition','ModifiedBy')       IS NULL ALTER TABLE dbo.Requisition ADD ModifiedBy int NULL;
IF COL_LENGTH('dbo.Requisition','ModifiedDate')     IS NULL ALTER TABLE dbo.Requisition ADD ModifiedDate datetime NULL;
IF COL_LENGTH('dbo.RequisitionDetail','IssuedQty')  IS NULL ALTER TABLE dbo.RequisitionDetail ADD IssuedQty decimal(18,4) NOT NULL CONSTRAINT DF_ReqDetail_IssuedQty DEFAULT 0;
GO

/* ---------- 3. Stock Issue ---------- */
IF OBJECT_ID('dbo.INV_StockIssue') IS NULL
CREATE TABLE dbo.INV_StockIssue
(
    IssueID      bigint IDENTITY(1,1) PRIMARY KEY,
    IssueNo      varchar(50)  NOT NULL,
    IssueDate    datetime     NOT NULL,
    WarehouseID  int          NOT NULL,
    ReqID        bigint       NULL,
    WorkOrderID  bigint       NULL,
    IssuedTo     varchar(200) NULL,
    Remarks      varchar(500) NULL,
    Status       varchar(30)  NOT NULL DEFAULT 'Issued',
    CompanyID    bigint       NULL,
    CreatedBy    int          NULL,
    CreationDate datetime     NOT NULL DEFAULT GETDATE(),
    CONSTRAINT UQ_INV_StockIssue_No UNIQUE (IssueNo)
);
GO
IF OBJECT_ID('dbo.INV_StockIssueDetail') IS NULL
CREATE TABLE dbo.INV_StockIssueDetail
(
    ID          bigint IDENTITY(1,1) PRIMARY KEY,
    IssueID     bigint        NOT NULL REFERENCES dbo.INV_StockIssue(IssueID),
    ReqDetailID bigint        NULL,
    ItemID      int           NOT NULL,
    UnitID      int           NOT NULL,
    IssueQty    decimal(18,4) NOT NULL,
    Rate        decimal(18,4) NOT NULL DEFAULT 0,
    Amount      decimal(18,4) NOT NULL DEFAULT 0,
    Remarks     varchar(300)  NULL
);
GO

/* ---------- 4. Stock Transfer ---------- */
IF OBJECT_ID('dbo.INV_StockTransfer') IS NULL
CREATE TABLE dbo.INV_StockTransfer
(
    TransferID      bigint IDENTITY(1,1) PRIMARY KEY,
    TransferNo      varchar(50)  NOT NULL,
    TransferDate    datetime     NOT NULL,
    FromWarehouseID int          NOT NULL,
    ToWarehouseID   int          NOT NULL,
    Remarks         varchar(500) NULL,
    Status          varchar(30)  NOT NULL DEFAULT 'Completed',
    CompanyID       bigint       NULL,
    CreatedBy       int          NULL,
    CreationDate    datetime     NOT NULL DEFAULT GETDATE(),
    CONSTRAINT UQ_INV_StockTransfer_No UNIQUE (TransferNo)
);
GO
IF OBJECT_ID('dbo.INV_StockTransferDetail') IS NULL
CREATE TABLE dbo.INV_StockTransferDetail
(
    ID         bigint IDENTITY(1,1) PRIMARY KEY,
    TransferID bigint        NOT NULL REFERENCES dbo.INV_StockTransfer(TransferID),
    ItemID     int           NOT NULL,
    UnitID     int           NOT NULL,
    Qty        decimal(18,4) NOT NULL,
    Rate       decimal(18,4) NOT NULL DEFAULT 0,
    Remarks    varchar(300)  NULL
);
GO

/* ---------- 5. Stock Adjustment ---------- */
IF OBJECT_ID('dbo.INV_StockAdjustment') IS NULL
CREATE TABLE dbo.INV_StockAdjustment
(
    AdjID        bigint IDENTITY(1,1) PRIMARY KEY,
    AdjNo        varchar(50)  NOT NULL,
    AdjDate      datetime     NOT NULL,
    WarehouseID  int          NOT NULL,
    Reason       varchar(200) NULL,      -- Damage / Loss / Found / Opening / Correction ...
    PVID         bigint       NULL,      -- generated from a Physical Verification
    Remarks      varchar(500) NULL,
    Status       varchar(30)  NOT NULL DEFAULT 'Posted',
    CompanyID    bigint       NULL,
    CreatedBy    int          NULL,
    CreationDate datetime     NOT NULL DEFAULT GETDATE(),
    CONSTRAINT UQ_INV_StockAdjustment_No UNIQUE (AdjNo)
);
GO
IF OBJECT_ID('dbo.INV_StockAdjustmentDetail') IS NULL
CREATE TABLE dbo.INV_StockAdjustmentDetail
(
    ID      bigint IDENTITY(1,1) PRIMARY KEY,
    AdjID   bigint        NOT NULL REFERENCES dbo.INV_StockAdjustment(AdjID),
    ItemID  int           NOT NULL,
    UnitID  int           NOT NULL,
    AdjQty  decimal(18,4) NOT NULL,      -- signed: + increase, - decrease
    Rate    decimal(18,4) NOT NULL DEFAULT 0,
    Remarks varchar(300)  NULL
);
GO

/* ---------- 6. Physical Stock Verification ---------- */
IF OBJECT_ID('dbo.INV_PhysicalVerification') IS NULL
CREATE TABLE dbo.INV_PhysicalVerification
(
    PVID         bigint IDENTITY(1,1) PRIMARY KEY,
    PVNo         varchar(50)  NOT NULL,
    PVDate       datetime     NOT NULL,
    WarehouseID  int          NOT NULL,
    Remarks      varchar(500) NULL,
    Status       varchar(30)  NOT NULL DEFAULT 'Draft',   -- Draft / Posted
    AdjID        bigint       NULL,
    CompanyID    bigint       NULL,
    CreatedBy    int          NULL,
    CreationDate datetime     NOT NULL DEFAULT GETDATE(),
    PostedBy     int          NULL,
    PostedDate   datetime     NULL,
    CONSTRAINT UQ_INV_PhysicalVerification_No UNIQUE (PVNo)
);
GO
IF OBJECT_ID('dbo.INV_PhysicalVerificationDetail') IS NULL
CREATE TABLE dbo.INV_PhysicalVerificationDetail
(
    ID          bigint IDENTITY(1,1) PRIMARY KEY,
    PVID        bigint        NOT NULL REFERENCES dbo.INV_PhysicalVerification(PVID),
    ItemID      int           NOT NULL,
    UnitID      int           NOT NULL,
    SystemQty   decimal(18,4) NOT NULL DEFAULT 0,
    PhysicalQty decimal(18,4) NOT NULL DEFAULT 0,
    DiffQty     AS (PhysicalQty - SystemQty),
    Remarks     varchar(300)  NULL
);
GO

/* ---------- 7. Indexes on the ledger ---------- */
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'IX_StockTransaction_Item_WH' AND object_id = OBJECT_ID('dbo.StockTransaction'))
    CREATE INDEX IX_StockTransaction_Item_WH ON dbo.StockTransaction (ItemID, WarehouseID) INCLUDE (TransactionQty, Rate, TransactionDate, Status, DocumentTypeID);
GO

/* ---------- 8. Table type used by every save procedure ---------- */
IF TYPE_ID('dbo.INV_LineType') IS NULL
CREATE TYPE dbo.INV_LineType AS TABLE
(
    ItemID  int           NOT NULL,
    UnitID  int           NULL,
    Qty     decimal(18,4) NOT NULL,
    Rate    decimal(18,4) NULL,
    Remarks varchar(300)  NULL,
    RefID   bigint        NULL      -- e.g. RequisitionDetail.ID for issue against MR
);
GO

/* ---------- 9. Functions ---------- */
CREATE OR ALTER FUNCTION dbo.FN_INV_Stock (@ItemID int, @WarehouseID int)
RETURNS decimal(18,4)
AS
BEGIN
    RETURN ISNULL((SELECT SUM(TransactionQty) FROM dbo.StockTransaction
                   WHERE ItemID = @ItemID AND WarehouseID = @WarehouseID AND ISNULL(Status,1) = 1), 0);
END
GO
-- Weighted average receipt rate up to a date; falls back to item master purchase rate.
CREATE OR ALTER FUNCTION dbo.FN_INV_AvgRate (@ItemID int, @AsOn datetime)
RETURNS decimal(18,4)
AS
BEGIN
    DECLARE @r decimal(18,4);
    SELECT @r = SUM(TransactionQty * Rate) / NULLIF(SUM(TransactionQty), 0)
    FROM dbo.StockTransaction
    WHERE ItemID = @ItemID AND ISNULL(Status,1) = 1 AND TransactionQty > 0 AND ISNULL(Rate,0) > 0
      AND (@AsOn IS NULL OR TransactionDate < DATEADD(DAY, 1, CAST(CAST(@AsOn AS date) AS datetime)));
    IF @r IS NULL OR @r <= 0
        SELECT @r = ISNULL(PurchaseRate, 0) FROM dbo.Item_Setup WHERE ID = @ItemID;
    RETURN ISNULL(@r, 0);
END
GO

/* ---------- 10. Document numbering ---------- */
CREATE OR ALTER PROCEDURE dbo.USP_INV_NextDocNo
    @Prefix varchar(10), @DocNo varchar(50) OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @key varchar(100) = @Prefix + '-' + CAST(YEAR(GETDATE()) AS varchar(4));
    DECLARE @n int;
    UPDATE dbo.MST_DocumentNumber WITH (UPDLOCK, HOLDLOCK)
        SET @n = RunningNo = ISNULL(RunningNo, 0) + 1 WHERE DocType = @key;
    IF @@ROWCOUNT = 0
    BEGIN
        INSERT INTO dbo.MST_DocumentNumber (DocType, Prefix, RunningNo, YearWise) VALUES (@key, @Prefix, 1, 1);
        SET @n = 1;
    END
    SET @DocNo = @key + '-' + RIGHT('00000' + CAST(@n AS varchar(10)), 5);
END
GO

/* ---------- 11. Work Order save ---------- */
CREATE OR ALTER PROCEDURE dbo.USP_INV_WO_Save
    @WorkOrderID bigint = 0, @WODate datetime, @ProductName varchar(300), @LineID int = NULL,
    @PlannedQty decimal(18,4) = 0, @StartDate datetime = NULL, @EndDate datetime = NULL,
    @Status varchar(30) = 'Planned', @Remarks varchar(500) = NULL,
    @UserID int, @CompanyID bigint = NULL,
    @Lines dbo.INV_LineType READONLY, @NewID bigint OUTPUT
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    BEGIN TRY
        IF LTRIM(RTRIM(ISNULL(@ProductName,''))) = '' THROW 50001, 'Product / job name is required.', 1;
        IF NOT EXISTS (SELECT 1 FROM @Lines) THROW 50001, 'Add at least one material line.', 1;
        IF EXISTS (SELECT 1 FROM @Lines WHERE Qty <= 0) THROW 50001, 'Material quantity must be greater than zero.', 1;
        IF EXISTS (SELECT 1 FROM @Lines GROUP BY ItemID HAVING COUNT(*) > 1) THROW 50001, 'Same item added more than once.', 1;
        IF @EndDate IS NOT NULL AND @StartDate IS NOT NULL AND @EndDate < @StartDate THROW 50001, 'End date is before start date.', 1;
        IF @Status NOT IN ('Planned','Released','InProgress','Completed','Cancelled') THROW 50001, 'Invalid work order status.', 1;

        BEGIN TRAN;
        IF ISNULL(@WorkOrderID,0) = 0
        BEGIN
            DECLARE @no varchar(50);
            EXEC dbo.USP_INV_NextDocNo 'WO', @no OUTPUT;
            INSERT INTO dbo.INV_WorkOrder (WONo, WODate, ProductName, LineID, PlannedQty, StartDate, EndDate, Status, Remarks, CompanyID, CreatedBy)
            VALUES (@no, @WODate, @ProductName, @LineID, @PlannedQty, @StartDate, @EndDate, @Status, @Remarks, @CompanyID, @UserID);
            SET @WorkOrderID = SCOPE_IDENTITY();
        END
        ELSE
        BEGIN
            IF NOT EXISTS (SELECT 1 FROM dbo.INV_WorkOrder WHERE WorkOrderID = @WorkOrderID) THROW 50001, 'Work order not found.', 1;
            IF EXISTS (SELECT 1 FROM dbo.INV_WorkOrder WHERE WorkOrderID = @WorkOrderID AND Status IN ('Completed','Cancelled'))
                THROW 50001, 'Completed / cancelled work order cannot be edited.', 1;
            UPDATE dbo.INV_WorkOrder SET WODate=@WODate, ProductName=@ProductName, LineID=@LineID, PlannedQty=@PlannedQty,
                   StartDate=@StartDate, EndDate=@EndDate, Status=@Status, Remarks=@Remarks, ModifiedBy=@UserID, ModifiedDate=GETDATE()
            WHERE WorkOrderID = @WorkOrderID;
            IF EXISTS (SELECT 1 FROM dbo.INV_WorkOrderMaterial m
                       WHERE m.WorkOrderID=@WorkOrderID AND m.IssuedQty>0 AND NOT EXISTS (SELECT 1 FROM @Lines l WHERE l.ItemID=m.ItemID))
                THROW 50001, 'A material that is already issued cannot be removed.', 1;
            DELETE FROM dbo.INV_WorkOrderMaterial WHERE WorkOrderID=@WorkOrderID AND IssuedQty=0
                   AND ItemID NOT IN (SELECT ItemID FROM @Lines);
        END

        UPDATE m SET PlannedQty = l.Qty, Remarks = l.Remarks
        FROM dbo.INV_WorkOrderMaterial m JOIN @Lines l ON l.ItemID = m.ItemID WHERE m.WorkOrderID = @WorkOrderID;

        INSERT INTO dbo.INV_WorkOrderMaterial (WorkOrderID, ItemID, UnitID, PlannedQty, Remarks)
        SELECT @WorkOrderID, l.ItemID, ISNULL(NULLIF(l.UnitID,0), i.UnitID), l.Qty, l.Remarks
        FROM @Lines l JOIN dbo.Item_Setup i ON i.ID = l.ItemID
        WHERE NOT EXISTS (SELECT 1 FROM dbo.INV_WorkOrderMaterial m WHERE m.WorkOrderID=@WorkOrderID AND m.ItemID=l.ItemID);

        SET @NewID = @WorkOrderID;
        COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK; THROW;
    END CATCH
END
GO

/* ---------- 12. Material Requisition: create / edit ---------- */
CREATE OR ALTER PROCEDURE dbo.USP_INV_MR_Save
    @ReqID bigint = 0, @ReqDate datetime, @WarehouseID int, @WorkOrderID bigint = NULL,
    @Remarks varchar(500) = NULL, @UserID int, @CompanyID int = NULL,
    @Lines dbo.INV_LineType READONLY, @NewID bigint OUTPUT
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    BEGIN TRY
        IF ISNULL(@WarehouseID,0) <= 0 THROW 50001, 'Please select warehouse.', 1;
        IF NOT EXISTS (SELECT 1 FROM @Lines) THROW 50001, 'Add at least one item.', 1;
        IF EXISTS (SELECT 1 FROM @Lines WHERE Qty <= 0) THROW 50001, 'Quantity must be greater than zero.', 1;
        IF EXISTS (SELECT 1 FROM @Lines GROUP BY ItemID HAVING COUNT(*) > 1) THROW 50001, 'Same item added more than once.', 1;
        IF EXISTS (SELECT 1 FROM @Lines l WHERE NOT EXISTS (SELECT 1 FROM dbo.Item_Setup i WHERE i.ID=l.ItemID)) THROW 50001, 'Invalid item.', 1;
        IF @WorkOrderID IS NOT NULL AND NOT EXISTS (SELECT 1 FROM dbo.INV_WorkOrder WHERE WorkOrderID=@WorkOrderID) THROW 50001, 'Work order not found.', 1;

        BEGIN TRAN;
        IF ISNULL(@ReqID,0) = 0
        BEGIN
            DECLARE @no varchar(50);
            EXEC dbo.USP_INV_NextDocNo 'MR', @no OUTPUT;
            INSERT INTO dbo.Requisition (ReqNo, ReqDate, WarehouseID, Remarks, Status, CreationDate, CreatedBy, CompanyID, WorkOrderID)
            VALUES (@no, @ReqDate, @WarehouseID, @Remarks, 'Pending', GETDATE(), @UserID, @CompanyID, @WorkOrderID);
            SET @ReqID = SCOPE_IDENTITY();
        END
        ELSE
        BEGIN
            DECLARE @st varchar(50);
            SELECT @st = Status FROM dbo.Requisition WITH (UPDLOCK) WHERE ID = @ReqID;
            IF @st IS NULL THROW 50001, 'Requisition not found.', 1;
            IF @st NOT IN ('Pending','Rejected') THROW 50001, 'Only Pending or Rejected requisition can be edited.', 1;
            UPDATE dbo.Requisition SET ReqDate=@ReqDate, WarehouseID=@WarehouseID, Remarks=@Remarks, WorkOrderID=@WorkOrderID,
                   Status='Pending', ApprovedBy=NULL, ApprovalDate=NULL, ApprovalRemarks=NULL,
                   ModifiedBy=@UserID, ModifiedDate=GETDATE()
            WHERE ID = @ReqID;
            DELETE FROM dbo.RequisitionDetail WHERE ReqID = @ReqID;
        END

        INSERT INTO dbo.RequisitionDetail (ReqID, ItemID, UnitID, Quantity, Remarks, IssuedQty)
        SELECT @ReqID, l.ItemID, ISNULL(NULLIF(l.UnitID,0), i.UnitID), l.Qty, l.Remarks, 0
        FROM @Lines l JOIN dbo.Item_Setup i ON i.ID = l.ItemID;

        SET @NewID = @ReqID;
        COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK; THROW;
    END CATCH
END
GO

/* ---------- 13. Material Requisition: approval ---------- */
CREATE OR ALTER PROCEDURE dbo.USP_INV_MR_Approve
    @ReqID bigint, @Action varchar(20), @UserID int, @Remarks varchar(500) = NULL
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    BEGIN TRY
        IF @Action NOT IN ('Approved','Rejected') THROW 50001, 'Invalid action.', 1;
        IF @Action = 'Rejected' AND LTRIM(RTRIM(ISNULL(@Remarks,''))) = '' THROW 50001, 'Rejection reason is required.', 1;
        BEGIN TRAN;
        DECLARE @st varchar(50), @creator int;
        SELECT @st = Status, @creator = CreatedBy FROM dbo.Requisition WITH (UPDLOCK) WHERE ID = @ReqID;
        IF @st IS NULL THROW 50001, 'Requisition not found.', 1;
        IF @st <> 'Pending' THROW 50001, 'Only Pending requisition can be approved / rejected.', 1;
        IF @creator = @UserID THROW 50001, 'Requisition creator cannot approve their own requisition.', 1;
        UPDATE dbo.Requisition SET Status=@Action, ApprovedBy=@UserID, ApprovalDate=GETDATE(), ApprovalRemarks=@Remarks WHERE ID=@ReqID;
        COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK; THROW;
    END CATCH
END
GO

/* ---------- 14. Material Requisition report ---------- */
CREATE OR ALTER PROCEDURE dbo.USP_INV_MR_Report
    @FromDate datetime = NULL, @ToDate datetime = NULL, @Status varchar(50) = NULL,
    @WarehouseID int = NULL, @WorkOrderID bigint = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SELECT r.ID AS ReqID, r.ReqNo, r.ReqDate, w.WarehouseName, r.Status,
           wo.WONo, u.FullName AS CreatedByName, a.FullName AS ApprovedByName, r.ApprovalDate, r.ApprovalRemarks,
           i.ItemCode, i.ItemName, un.UnitName,
           d.Quantity AS ReqQty, ISNULL(d.IssuedQty,0) AS IssuedQty, d.Quantity - ISNULL(d.IssuedQty,0) AS BalanceQty,
           dbo.FN_INV_Stock(d.ItemID, r.WarehouseID) AS AvailableStock
    FROM dbo.Requisition r
    JOIN dbo.RequisitionDetail d ON d.ReqID = r.ID
    LEFT JOIN dbo.Warehouse_Setup w ON w.ID = r.WarehouseID
    LEFT JOIN dbo.Item_Setup i ON i.ID = d.ItemID
    LEFT JOIN dbo.Item_Unit un ON un.Id = d.UnitID
    LEFT JOIN dbo.INV_WorkOrder wo ON wo.WorkOrderID = r.WorkOrderID
    LEFT JOIN dbo.User_Setup u ON u.ID = r.CreatedBy
    LEFT JOIN dbo.User_Setup a ON a.ID = r.ApprovedBy
    WHERE (@FromDate IS NULL OR r.ReqDate >= @FromDate)
      AND (@ToDate IS NULL OR r.ReqDate < DATEADD(DAY,1,@ToDate))
      AND (@Status IS NULL OR @Status = '' OR r.Status = @Status)
      AND (@WarehouseID IS NULL OR @WarehouseID = 0 OR r.WarehouseID = @WarehouseID)
      AND (@WorkOrderID IS NULL OR @WorkOrderID = 0 OR r.WorkOrderID = @WorkOrderID)
    ORDER BY r.ReqDate DESC, r.ID DESC, i.ItemName;
END
GO

/* ---------- 15. Stock Issue (against MR / Work Order / direct) ---------- */
CREATE OR ALTER PROCEDURE dbo.USP_INV_Issue_Save
    @IssueDate datetime, @WarehouseID int, @ReqID bigint = NULL, @WorkOrderID bigint = NULL,
    @IssuedTo varchar(200) = NULL, @Remarks varchar(500) = NULL,
    @UserID int, @CompanyID bigint = NULL,
    @Lines dbo.INV_LineType READONLY, @NewID bigint OUTPUT
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    BEGIN TRY
        IF ISNULL(@WarehouseID,0) <= 0 THROW 50001, 'Please select warehouse.', 1;
        IF NOT EXISTS (SELECT 1 FROM @Lines) THROW 50001, 'Add at least one item.', 1;
        IF EXISTS (SELECT 1 FROM @Lines WHERE Qty <= 0) THROW 50001, 'Issue quantity must be greater than zero.', 1;
        IF @IssueDate > GETDATE() + 1 THROW 50001, 'Issue date cannot be in the future.', 1;

        BEGIN TRAN;
        DECLARE @biz int = (SELECT BusinessID FROM dbo.User_Setup WHERE ID = @UserID);

        IF @ReqID IS NOT NULL AND @ReqID > 0
        BEGIN
            DECLARE @rs varchar(50), @rwo bigint;
            SELECT @rs = Status, @rwo = WorkOrderID FROM dbo.Requisition WITH (UPDLOCK) WHERE ID = @ReqID;
            IF @rs IS NULL THROW 50001, 'Requisition not found.', 1;
            IF @rs NOT IN ('Approved','Partially Issued') THROW 50001, 'Requisition must be Approved before issue.', 1;
            IF EXISTS (SELECT 1 FROM @Lines WHERE RefID IS NULL) THROW 50001, 'Every line must reference a requisition line.', 1;
            IF EXISTS (SELECT 1 FROM @Lines l LEFT JOIN dbo.RequisitionDetail d ON d.ID=l.RefID AND d.ReqID=@ReqID
                       WHERE d.ID IS NULL OR d.ItemID <> l.ItemID) THROW 50001, 'Line does not belong to the requisition.', 1;
            IF EXISTS (SELECT 1 FROM @Lines l JOIN dbo.RequisitionDetail d ON d.ID=l.RefID
                       WHERE l.Qty > d.Quantity - ISNULL(d.IssuedQty,0))
                THROW 50001, 'Issue quantity exceeds the pending requisition balance.', 1;
            IF @WorkOrderID IS NULL SET @WorkOrderID = @rwo;
        END
        ELSE SET @ReqID = NULL;

        -- stock availability (locked so two issues cannot both take the last unit)
        DECLARE @bad varchar(300) = NULL;
        SELECT TOP 1 @bad = i.ItemName + ' (available ' + CAST(CAST(ISNULL(s.Bal,0) AS decimal(18,2)) AS varchar(30)) + ', required ' + CAST(CAST(x.Q AS decimal(18,2)) AS varchar(30)) + ')'
        FROM (SELECT ItemID, SUM(Qty) Q FROM @Lines GROUP BY ItemID) x
        JOIN dbo.Item_Setup i ON i.ID = x.ItemID
        OUTER APPLY (SELECT SUM(TransactionQty) Bal FROM dbo.StockTransaction WITH (UPDLOCK, HOLDLOCK)
                     WHERE ItemID = x.ItemID AND WarehouseID = @WarehouseID AND ISNULL(Status,1)=1) s
        WHERE ISNULL(s.Bal,0) < x.Q;
        IF @bad IS NOT NULL BEGIN DECLARE @m varchar(400) = 'Insufficient stock: ' + @bad; THROW 50001, @m, 1; END

        DECLARE @no varchar(50);
        EXEC dbo.USP_INV_NextDocNo 'SI', @no OUTPUT;
        INSERT INTO dbo.INV_StockIssue (IssueNo, IssueDate, WarehouseID, ReqID, WorkOrderID, IssuedTo, Remarks, CompanyID, CreatedBy)
        VALUES (@no, @IssueDate, @WarehouseID, @ReqID, @WorkOrderID, @IssuedTo, @Remarks, @CompanyID, @UserID);
        DECLARE @id bigint = SCOPE_IDENTITY();

        INSERT INTO dbo.INV_StockIssueDetail (IssueID, ReqDetailID, ItemID, UnitID, IssueQty, Rate, Amount, Remarks)
        SELECT @id, l.RefID, l.ItemID, ISNULL(NULLIF(l.UnitID,0), i.UnitID), l.Qty,
               dbo.FN_INV_AvgRate(l.ItemID, NULL), l.Qty * dbo.FN_INV_AvgRate(l.ItemID, NULL), l.Remarks
        FROM @Lines l JOIN dbo.Item_Setup i ON i.ID = l.ItemID;

        INSERT INTO dbo.StockTransaction (DocumentTypeID, DocumentNo, TransactionDate, DocumentDate, ItemID, UnitID, WarehouseID,
                                          Rate, TransactionQty, Status, CompanyID, BusinessID, CreatedBy, CreationDate)
        SELECT 23, @id, GETDATE(), @IssueDate, ItemID, UnitID, @WarehouseID, Rate, -IssueQty, 1, @CompanyID, @biz, @UserID, GETDATE()
        FROM dbo.INV_StockIssueDetail WHERE IssueID = @id;

        IF @ReqID IS NOT NULL
        BEGIN
            UPDATE d SET IssuedQty = ISNULL(d.IssuedQty,0) + l.Qty
            FROM dbo.RequisitionDetail d JOIN @Lines l ON l.RefID = d.ID;
            UPDATE dbo.Requisition SET Status =
                CASE WHEN EXISTS (SELECT 1 FROM dbo.RequisitionDetail WHERE ReqID=@ReqID AND ISNULL(IssuedQty,0) < Quantity)
                     THEN 'Partially Issued' ELSE 'Issued' END
            WHERE ID = @ReqID;
        END

        IF @WorkOrderID IS NOT NULL
        BEGIN
            UPDATE m SET IssuedQty = m.IssuedQty + x.Q
            FROM dbo.INV_WorkOrderMaterial m
            JOIN (SELECT ItemID, SUM(Qty) Q FROM @Lines GROUP BY ItemID) x ON x.ItemID = m.ItemID
            WHERE m.WorkOrderID = @WorkOrderID;
            UPDATE dbo.INV_WorkOrder SET Status='InProgress' WHERE WorkOrderID=@WorkOrderID AND Status IN ('Planned','Released');
        END

        SET @NewID = @id;
        COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK; THROW;
    END CATCH
END
GO

/* ---------- 16. Stock Transfer ---------- */
CREATE OR ALTER PROCEDURE dbo.USP_INV_Transfer_Save
    @TransferDate datetime, @FromWarehouseID int, @ToWarehouseID int, @Remarks varchar(500) = NULL,
    @UserID int, @CompanyID bigint = NULL,
    @Lines dbo.INV_LineType READONLY, @NewID bigint OUTPUT
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    BEGIN TRY
        IF ISNULL(@FromWarehouseID,0) <= 0 OR ISNULL(@ToWarehouseID,0) <= 0 THROW 50001, 'Select both warehouses.', 1;
        IF @FromWarehouseID = @ToWarehouseID THROW 50001, 'Source and destination warehouse must be different.', 1;
        IF NOT EXISTS (SELECT 1 FROM @Lines) THROW 50001, 'Add at least one item.', 1;
        IF EXISTS (SELECT 1 FROM @Lines WHERE Qty <= 0) THROW 50001, 'Quantity must be greater than zero.', 1;

        BEGIN TRAN;
        DECLARE @biz int = (SELECT BusinessID FROM dbo.User_Setup WHERE ID = @UserID);
        DECLARE @bad varchar(300) = NULL;
        SELECT TOP 1 @bad = i.ItemName + ' (available ' + CAST(CAST(ISNULL(s.Bal,0) AS decimal(18,2)) AS varchar(30)) + ', required ' + CAST(CAST(x.Q AS decimal(18,2)) AS varchar(30)) + ')'
        FROM (SELECT ItemID, SUM(Qty) Q FROM @Lines GROUP BY ItemID) x
        JOIN dbo.Item_Setup i ON i.ID = x.ItemID
        OUTER APPLY (SELECT SUM(TransactionQty) Bal FROM dbo.StockTransaction WITH (UPDLOCK, HOLDLOCK)
                     WHERE ItemID = x.ItemID AND WarehouseID = @FromWarehouseID AND ISNULL(Status,1)=1) s
        WHERE ISNULL(s.Bal,0) < x.Q;
        IF @bad IS NOT NULL BEGIN DECLARE @m varchar(400) = 'Insufficient stock: ' + @bad; THROW 50001, @m, 1; END

        DECLARE @no varchar(50);
        EXEC dbo.USP_INV_NextDocNo 'ST', @no OUTPUT;
        INSERT INTO dbo.INV_StockTransfer (TransferNo, TransferDate, FromWarehouseID, ToWarehouseID, Remarks, CompanyID, CreatedBy)
        VALUES (@no, @TransferDate, @FromWarehouseID, @ToWarehouseID, @Remarks, @CompanyID, @UserID);
        DECLARE @id bigint = SCOPE_IDENTITY();

        INSERT INTO dbo.INV_StockTransferDetail (TransferID, ItemID, UnitID, Qty, Rate, Remarks)
        SELECT @id, l.ItemID, ISNULL(NULLIF(l.UnitID,0), i.UnitID), l.Qty, dbo.FN_INV_AvgRate(l.ItemID, NULL), l.Remarks
        FROM @Lines l JOIN dbo.Item_Setup i ON i.ID = l.ItemID;

        INSERT INTO dbo.StockTransaction (DocumentTypeID, DocumentNo, TransactionDate, DocumentDate, ItemID, UnitID, WarehouseID,
                                          Rate, TransactionQty, Status, CompanyID, BusinessID, CreatedBy, CreationDate)
        SELECT 24, @id, GETDATE(), @TransferDate, ItemID, UnitID, @FromWarehouseID, Rate, -Qty, 1, @CompanyID, @biz, @UserID, GETDATE()
        FROM dbo.INV_StockTransferDetail WHERE TransferID = @id
        UNION ALL
        SELECT 24, @id, GETDATE(), @TransferDate, ItemID, UnitID, @ToWarehouseID, Rate, Qty, 1, @CompanyID, @biz, @UserID, GETDATE()
        FROM dbo.INV_StockTransferDetail WHERE TransferID = @id;

        SET @NewID = @id;
        COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK; THROW;
    END CATCH
END
GO

/* ---------- 17. Stock Adjustment (Qty is signed) ---------- */
CREATE OR ALTER PROCEDURE dbo.USP_INV_Adjustment_Save
    @AdjDate datetime, @WarehouseID int, @Reason varchar(200) = NULL, @PVID bigint = NULL,
    @Remarks varchar(500) = NULL, @UserID int, @CompanyID bigint = NULL,
    @Lines dbo.INV_LineType READONLY, @NewID bigint OUTPUT
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    BEGIN TRY
        IF ISNULL(@WarehouseID,0) <= 0 THROW 50001, 'Please select warehouse.', 1;
        IF NOT EXISTS (SELECT 1 FROM @Lines) THROW 50001, 'Add at least one item.', 1;
        IF EXISTS (SELECT 1 FROM @Lines WHERE Qty = 0) THROW 50001, 'Adjustment quantity cannot be zero.', 1;
        IF LTRIM(RTRIM(ISNULL(@Reason,''))) = '' THROW 50001, 'Reason is required.', 1;

        DECLARE @own bit = CASE WHEN @@TRANCOUNT = 0 THEN 1 ELSE 0 END;
        IF @own = 1 BEGIN TRAN;
        DECLARE @biz int = (SELECT BusinessID FROM dbo.User_Setup WHERE ID = @UserID);

        DECLARE @bad varchar(300) = NULL;
        SELECT TOP 1 @bad = i.ItemName + ' (available ' + CAST(CAST(ISNULL(s.Bal,0) AS decimal(18,2)) AS varchar(30)) + ', reducing ' + CAST(CAST(-x.Q AS decimal(18,2)) AS varchar(30)) + ')'
        FROM (SELECT ItemID, SUM(Qty) Q FROM @Lines GROUP BY ItemID HAVING SUM(Qty) < 0) x
        JOIN dbo.Item_Setup i ON i.ID = x.ItemID
        OUTER APPLY (SELECT SUM(TransactionQty) Bal FROM dbo.StockTransaction WITH (UPDLOCK, HOLDLOCK)
                     WHERE ItemID = x.ItemID AND WarehouseID = @WarehouseID AND ISNULL(Status,1)=1) s
        WHERE ISNULL(s.Bal,0) + x.Q < 0;
        IF @bad IS NOT NULL BEGIN DECLARE @m varchar(400) = 'Adjustment would make stock negative: ' + @bad; THROW 50001, @m, 1; END

        DECLARE @no varchar(50);
        EXEC dbo.USP_INV_NextDocNo 'SA', @no OUTPUT;
        INSERT INTO dbo.INV_StockAdjustment (AdjNo, AdjDate, WarehouseID, Reason, PVID, Remarks, CompanyID, CreatedBy)
        VALUES (@no, @AdjDate, @WarehouseID, @Reason, @PVID, @Remarks, @CompanyID, @UserID);
        DECLARE @id bigint = SCOPE_IDENTITY();

        INSERT INTO dbo.INV_StockAdjustmentDetail (AdjID, ItemID, UnitID, AdjQty, Rate, Remarks)
        SELECT @id, l.ItemID, ISNULL(NULLIF(l.UnitID,0), i.UnitID), l.Qty,
               CASE WHEN l.Qty > 0 AND ISNULL(l.Rate,0) > 0 THEN l.Rate ELSE dbo.FN_INV_AvgRate(l.ItemID, NULL) END, l.Remarks
        FROM @Lines l JOIN dbo.Item_Setup i ON i.ID = l.ItemID;

        INSERT INTO dbo.StockTransaction (DocumentTypeID, DocumentNo, TransactionDate, DocumentDate, ItemID, UnitID, WarehouseID,
                                          Rate, TransactionQty, Status, CompanyID, BusinessID, CreatedBy, CreationDate)
        SELECT 25, @id, GETDATE(), @AdjDate, ItemID, UnitID, @WarehouseID, Rate, AdjQty, 1, @CompanyID, @biz, @UserID, GETDATE()
        FROM dbo.INV_StockAdjustmentDetail WHERE AdjID = @id;

        SET @NewID = @id;
        IF @own = 1 COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK; THROW;
    END CATCH
END
GO

/* ---------- 18. Physical Verification: save draft ---------- */
CREATE OR ALTER PROCEDURE dbo.USP_INV_PV_Save
    @PVID bigint = 0, @PVDate datetime, @WarehouseID int, @Remarks varchar(500) = NULL,
    @UserID int, @CompanyID bigint = NULL,
    @Lines dbo.INV_LineType READONLY, @NewID bigint OUTPUT      -- Qty = counted physical qty
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    BEGIN TRY
        IF ISNULL(@WarehouseID,0) <= 0 THROW 50001, 'Please select warehouse.', 1;
        IF NOT EXISTS (SELECT 1 FROM @Lines) THROW 50001, 'Add at least one item.', 1;
        IF EXISTS (SELECT 1 FROM @Lines WHERE Qty < 0) THROW 50001, 'Physical quantity cannot be negative.', 1;
        IF EXISTS (SELECT 1 FROM @Lines GROUP BY ItemID HAVING COUNT(*) > 1) THROW 50001, 'Same item added more than once.', 1;

        BEGIN TRAN;
        IF ISNULL(@PVID,0) = 0
        BEGIN
            DECLARE @no varchar(50);
            EXEC dbo.USP_INV_NextDocNo 'PV', @no OUTPUT;
            INSERT INTO dbo.INV_PhysicalVerification (PVNo, PVDate, WarehouseID, Remarks, CompanyID, CreatedBy)
            VALUES (@no, @PVDate, @WarehouseID, @Remarks, @CompanyID, @UserID);
            SET @PVID = SCOPE_IDENTITY();
        END
        ELSE
        BEGIN
            DECLARE @st varchar(30);
            SELECT @st = Status FROM dbo.INV_PhysicalVerification WITH (UPDLOCK) WHERE PVID = @PVID;
            IF @st IS NULL THROW 50001, 'Verification not found.', 1;
            IF @st <> 'Draft' THROW 50001, 'Posted verification cannot be edited.', 1;
            UPDATE dbo.INV_PhysicalVerification SET PVDate=@PVDate, WarehouseID=@WarehouseID, Remarks=@Remarks WHERE PVID=@PVID;
            DELETE FROM dbo.INV_PhysicalVerificationDetail WHERE PVID = @PVID;
        END
        INSERT INTO dbo.INV_PhysicalVerificationDetail (PVID, ItemID, UnitID, SystemQty, PhysicalQty, Remarks)
        SELECT @PVID, l.ItemID, ISNULL(NULLIF(l.UnitID,0), i.UnitID), dbo.FN_INV_Stock(l.ItemID, @WarehouseID), l.Qty, l.Remarks
        FROM @Lines l JOIN dbo.Item_Setup i ON i.ID = l.ItemID;
        SET @NewID = @PVID;
        COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK; THROW;
    END CATCH
END
GO

/* ---------- 19. Physical Verification: post (creates stock adjustment) ---------- */
CREATE OR ALTER PROCEDURE dbo.USP_INV_PV_Post
    @PVID bigint, @UserID int, @CompanyID bigint = NULL, @AdjID bigint OUTPUT
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    BEGIN TRY
        BEGIN TRAN;
        DECLARE @st varchar(30), @wh int, @date datetime, @no varchar(50);
        SELECT @st = Status, @wh = WarehouseID, @no = PVNo FROM dbo.INV_PhysicalVerification WITH (UPDLOCK) WHERE PVID = @PVID;
        IF @st IS NULL THROW 50001, 'Verification not found.', 1;
        IF @st <> 'Draft' THROW 50001, 'Verification is already posted.', 1;

        -- refresh system qty to the moment of posting
        UPDATE dbo.INV_PhysicalVerificationDetail SET SystemQty = dbo.FN_INV_Stock(ItemID, @wh) WHERE PVID = @PVID;

        DECLARE @L dbo.INV_LineType;
        INSERT INTO @L (ItemID, UnitID, Qty, Rate, Remarks)
        SELECT ItemID, UnitID, PhysicalQty - SystemQty, NULL, Remarks
        FROM dbo.INV_PhysicalVerificationDetail WHERE PVID = @PVID AND PhysicalQty <> SystemQty;

        SET @AdjID = NULL;
        IF EXISTS (SELECT 1 FROM @L)
        BEGIN
            SET @date = GETDATE();
            DECLARE @rem varchar(500) = 'Auto adjustment from Physical Verification ' + @no;
            EXEC dbo.USP_INV_Adjustment_Save @AdjDate=@date, @WarehouseID=@wh, @Reason='Physical Verification', @PVID=@PVID,
                 @Remarks=@rem, @UserID=@UserID, @CompanyID=@CompanyID, @Lines=@L, @NewID=@AdjID OUTPUT;
        END
        UPDATE dbo.INV_PhysicalVerification SET Status='Posted', AdjID=@AdjID, PostedBy=@UserID, PostedDate=GETDATE() WHERE PVID=@PVID;
        COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK; THROW;
    END CATCH
END
GO

/* ---------- 20. Stock Ledger ---------- */
CREATE OR ALTER PROCEDURE dbo.USP_INV_StockLedger
    @ItemID int, @WarehouseID int = NULL, @FromDate datetime, @ToDate datetime
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @open decimal(18,4) =
        ISNULL((SELECT SUM(TransactionQty) FROM dbo.StockTransaction
                WHERE ItemID=@ItemID AND (@WarehouseID IS NULL OR @WarehouseID=0 OR WarehouseID=@WarehouseID)
                  AND ISNULL(Status,1)=1 AND TransactionDate < @FromDate), 0);
    SELECT * FROM (
        SELECT CAST(NULL AS bigint) AS StockTransactionID, @FromDate AS TransactionDate, 'Opening Balance' AS DocType, '' AS DocNo,
               '' AS WarehouseName, CAST(0 AS decimal(18,4)) AS InQty, CAST(0 AS decimal(18,4)) AS OutQty, @open AS Balance,
               CAST(0 AS decimal(18,4)) AS Rate, 0 AS SortOrd
        UNION ALL
        SELECT t.StockTransactionID, t.TransactionDate, dt.DocumentTypeName,
               CASE t.DocumentTypeID WHEN 22 THEN g.GRNNo WHEN 23 THEN si.IssueNo WHEN 24 THEN tr.TransferNo
                    WHEN 25 THEN sa.AdjNo ELSE CAST(t.DocumentNo AS varchar(30)) END,
               w.WarehouseName,
               CASE WHEN t.TransactionQty > 0 THEN t.TransactionQty ELSE 0 END,
               CASE WHEN t.TransactionQty < 0 THEN -t.TransactionQty ELSE 0 END,
               @open + SUM(t.TransactionQty) OVER (ORDER BY t.TransactionDate, t.StockTransactionID ROWS UNBOUNDED PRECEDING),
               ISNULL(t.Rate,0), 1
        FROM dbo.StockTransaction t
        LEFT JOIN dbo.DocumentType dt ON dt.DocumentTypeID = t.DocumentTypeID
        LEFT JOIN dbo.Warehouse_Setup w ON w.ID = t.WarehouseID
        LEFT JOIN dbo.GRNMaster g ON t.DocumentTypeID=22 AND g.GRNID=t.DocumentNo
        LEFT JOIN dbo.INV_StockIssue si ON t.DocumentTypeID=23 AND si.IssueID=t.DocumentNo
        LEFT JOIN dbo.INV_StockTransfer tr ON t.DocumentTypeID=24 AND tr.TransferID=t.DocumentNo
        LEFT JOIN dbo.INV_StockAdjustment sa ON t.DocumentTypeID=25 AND sa.AdjID=t.DocumentNo
        WHERE t.ItemID=@ItemID AND (@WarehouseID IS NULL OR @WarehouseID=0 OR t.WarehouseID=@WarehouseID)
          AND ISNULL(t.Status,1)=1 AND t.TransactionDate >= @FromDate AND t.TransactionDate < DATEADD(DAY,1,@ToDate)
    ) q ORDER BY SortOrd, TransactionDate, StockTransactionID;
END
GO

/* ---------- 21. Stock Summary ---------- */
CREATE OR ALTER PROCEDURE dbo.USP_INV_StockSummary
    @WarehouseID int = NULL, @CategoryID int = NULL, @Search varchar(100) = NULL, @HideZero bit = 0
AS
BEGIN
    SET NOCOUNT ON;
    SELECT i.ID AS ItemID, i.ItemCode, i.ItemName, c.CategoryName, un.UnitName, w.WarehouseName,
           SUM(CASE WHEN t.TransactionQty > 0 THEN t.TransactionQty ELSE 0 END) AS TotalIn,
           SUM(CASE WHEN t.TransactionQty < 0 THEN -t.TransactionQty ELSE 0 END) AS TotalOut,
           SUM(t.TransactionQty) AS Balance,
           dbo.FN_INV_AvgRate(i.ID, NULL) AS AvgRate,
           SUM(t.TransactionQty) * dbo.FN_INV_AvgRate(i.ID, NULL) AS StockValue
    FROM dbo.StockTransaction t
    JOIN dbo.Item_Setup i ON i.ID = t.ItemID
    LEFT JOIN dbo.Item_Category c ON c.ID = i.CategoryID
    LEFT JOIN dbo.Item_Unit un ON un.Id = i.UnitID
    LEFT JOIN dbo.Warehouse_Setup w ON w.ID = t.WarehouseID
    WHERE ISNULL(t.Status,1)=1
      AND (@WarehouseID IS NULL OR @WarehouseID=0 OR t.WarehouseID=@WarehouseID)
      AND (@CategoryID IS NULL OR @CategoryID=0 OR i.CategoryID=@CategoryID)
      AND (@Search IS NULL OR @Search='' OR i.ItemName LIKE '%'+@Search+'%' OR i.ItemCode LIKE '%'+@Search+'%')
    GROUP BY i.ID, i.ItemCode, i.ItemName, c.CategoryName, un.UnitName, w.WarehouseName, t.WarehouseID
    HAVING (@HideZero = 0 OR SUM(t.TransactionQty) <> 0)
    ORDER BY i.ItemName, w.WarehouseName;
END
GO

/* ---------- 22. Stock Valuation ---------- */
CREATE OR ALTER PROCEDURE dbo.USP_INV_StockValuation
    @AsOnDate datetime = NULL, @WarehouseID int = NULL, @CategoryID int = NULL
AS
BEGIN
    SET NOCOUNT ON;
    IF @AsOnDate IS NULL SET @AsOnDate = GETDATE();
    SELECT i.ID AS ItemID, i.ItemCode, i.ItemName, c.CategoryName, un.UnitName,
           SUM(t.TransactionQty) AS Balance,
           dbo.FN_INV_AvgRate(i.ID, @AsOnDate) AS AvgRate,
           SUM(t.TransactionQty) * dbo.FN_INV_AvgRate(i.ID, @AsOnDate) AS StockValue,
           ISNULL(i.PurchaseRate,0) AS MasterRate
    FROM dbo.StockTransaction t
    JOIN dbo.Item_Setup i ON i.ID = t.ItemID
    LEFT JOIN dbo.Item_Category c ON c.ID = i.CategoryID
    LEFT JOIN dbo.Item_Unit un ON un.Id = i.UnitID
    WHERE ISNULL(t.Status,1)=1
      AND t.TransactionDate < DATEADD(DAY,1,CAST(CAST(@AsOnDate AS date) AS datetime))
      AND (@WarehouseID IS NULL OR @WarehouseID=0 OR t.WarehouseID=@WarehouseID)
      AND (@CategoryID IS NULL OR @CategoryID=0 OR i.CategoryID=@CategoryID)
    GROUP BY i.ID, i.ItemCode, i.ItemName, c.CategoryName, un.UnitName, i.PurchaseRate
    HAVING SUM(t.TransactionQty) <> 0
    ORDER BY c.CategoryName, i.ItemName;
END
GO

/* ---------- 23. Low Stock / Reorder alert ---------- */
CREATE OR ALTER PROCEDURE dbo.USP_INV_LowStock
    @WarehouseID int = NULL
AS
BEGIN
    SET NOCOUNT ON;
    ;WITH bal AS (
        SELECT i.ID, i.ItemCode, i.ItemName, c.CategoryName, un.UnitName,
               ISNULL(i.MinimumStock,0) AS MinStock, ISNULL(i.ReOrderLevel,0) AS ReorderLevel, ISNULL(i.MaximumStock,0) AS MaxStock,
               ISNULL((SELECT SUM(TransactionQty) FROM dbo.StockTransaction t
                       WHERE t.ItemID=i.ID AND ISNULL(t.Status,1)=1
                         AND (@WarehouseID IS NULL OR @WarehouseID=0 OR t.WarehouseID=@WarehouseID)),0) AS Balance
        FROM dbo.Item_Setup i
        LEFT JOIN dbo.Item_Category c ON c.ID=i.CategoryID
        LEFT JOIN dbo.Item_Unit un ON un.Id=i.UnitID
        WHERE ISNULL(i.Status,1)=1 AND (ISNULL(i.ReOrderLevel,0)>0 OR ISNULL(i.MinimumStock,0)>0)
    )
    SELECT ID AS ItemID, ItemCode, ItemName, CategoryName, UnitName, MinStock, ReorderLevel, MaxStock, Balance,
           CASE WHEN Balance <= 0 THEN 'Out of Stock'
                WHEN Balance < MinStock THEN 'Below Minimum'
                ELSE 'Reorder' END AS AlertStatus,
           CASE WHEN (CASE WHEN MaxStock>0 THEN MaxStock ELSE ReorderLevel*2 END) - Balance > 0
                THEN (CASE WHEN MaxStock>0 THEN MaxStock ELSE ReorderLevel*2 END) - Balance ELSE 0 END AS SuggestedOrderQty
    FROM bal
    WHERE Balance <= ReorderLevel OR Balance < MinStock
    ORDER BY CASE WHEN Balance <= 0 THEN 0 WHEN Balance < MinStock THEN 1 ELSE 2 END, ItemName;
END
GO

/* ---------- 24. Dashboard (several result sets) ---------- */
CREATE OR ALTER PROCEDURE dbo.USP_INV_Dashboard
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @lowCnt int, @outCnt int;
    DECLARE @a TABLE (ItemID int, ItemCode varchar(50), ItemName varchar(300), CategoryName varchar(100), UnitName varchar(100),
                      MinStock decimal(18,4), ReorderLevel decimal(18,4), MaxStock decimal(18,4), Balance decimal(18,4),
                      AlertStatus varchar(30), SuggestedOrderQty decimal(18,4));
    INSERT INTO @a EXEC dbo.USP_INV_LowStock NULL;
    SELECT @lowCnt = COUNT(*), @outCnt = SUM(CASE WHEN AlertStatus='Out of Stock' THEN 1 ELSE 0 END) FROM @a;

    -- 1. KPIs
    SELECT (SELECT COUNT(*) FROM dbo.Item_Setup WHERE ISNULL(Status,1)=1) AS TotalItems,
           ISNULL((SELECT SUM(b.Bal * dbo.FN_INV_AvgRate(b.ItemID, NULL))
                   FROM (SELECT ItemID, SUM(TransactionQty) Bal FROM dbo.StockTransaction WHERE ISNULL(Status,1)=1 GROUP BY ItemID) b),0) AS StockValue,
           ISNULL(@lowCnt,0) AS LowStockItems, ISNULL(@outCnt,0) AS OutOfStockItems,
           (SELECT COUNT(*) FROM dbo.Requisition WHERE Status='Pending') AS PendingMR,
           (SELECT COUNT(*) FROM dbo.Requisition WHERE Status IN ('Approved','Partially Issued')) AS AwaitingIssueMR,
           (SELECT COUNT(*) FROM dbo.INV_WorkOrder WHERE Status IN ('Planned','Released','InProgress')) AS OpenWorkOrders,
           (SELECT COUNT(*) FROM dbo.INV_StockIssue WHERE CAST(IssueDate AS date)=CAST(GETDATE() AS date)) AS TodayIssues,
           (SELECT COUNT(*) FROM dbo.INV_PhysicalVerification WHERE Status='Draft') AS DraftVerifications;

    -- 2. Low stock top 8
    SELECT TOP 8 ItemCode, ItemName, UnitName, ReorderLevel, Balance, AlertStatus FROM @a ORDER BY CASE AlertStatus WHEN 'Out of Stock' THEN 0 WHEN 'Below Minimum' THEN 1 ELSE 2 END, ItemName;

    -- 3. Stock value by warehouse
    SELECT w.WarehouseName, SUM(b.Bal * dbo.FN_INV_AvgRate(b.ItemID, NULL)) AS StockValue
    FROM (SELECT ItemID, WarehouseID, SUM(TransactionQty) Bal FROM dbo.StockTransaction WHERE ISNULL(Status,1)=1 GROUP BY ItemID, WarehouseID) b
    JOIN dbo.Warehouse_Setup w ON w.ID=b.WarehouseID
    GROUP BY w.WarehouseName HAVING SUM(b.Bal * dbo.FN_INV_AvgRate(b.ItemID, NULL)) <> 0
    ORDER BY 2 DESC;

    -- 4. Last 6 months in / out
    SELECT FORMAT(m.MonthStart,'MMM yyyy') AS MonthLabel,
           ISNULL(SUM(CASE WHEN t.TransactionQty>0 THEN t.TransactionQty END),0) AS InQty,
           ISNULL(SUM(CASE WHEN t.TransactionQty<0 THEN -t.TransactionQty END),0) AS OutQty
    FROM (SELECT DATEADD(MONTH,-n,DATEFROMPARTS(YEAR(GETDATE()),MONTH(GETDATE()),1)) AS MonthStart FROM (VALUES(0),(1),(2),(3),(4),(5)) v(n)) m
    LEFT JOIN dbo.StockTransaction t ON ISNULL(t.Status,1)=1 AND t.DocumentTypeID IN (22,23)
         AND t.TransactionDate >= m.MonthStart AND t.TransactionDate < DATEADD(MONTH,1,m.MonthStart)
    GROUP BY m.MonthStart ORDER BY m.MonthStart;

    -- 5. Recent movements
    SELECT TOP 10 t.TransactionDate, dt.DocumentTypeName, i.ItemName, w.WarehouseName, t.TransactionQty
    FROM dbo.StockTransaction t
    LEFT JOIN dbo.DocumentType dt ON dt.DocumentTypeID=t.DocumentTypeID
    LEFT JOIN dbo.Item_Setup i ON i.ID=t.ItemID
    LEFT JOIN dbo.Warehouse_Setup w ON w.ID=t.WarehouseID
    ORDER BY t.StockTransactionID DESC;
END
GO
PRINT 'Inventory schema installed.';
