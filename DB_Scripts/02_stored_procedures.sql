/* =====================================================================
   InvenTrack - 02 Stored procedures and functions
   Run against InvenTrackDB only, after 01_create_schema.sql:
       sqlcmd -S "localhost\MRR" -E -d InvenTrackDB -i 02_stored_procedures.sql
   Uses CREATE OR ALTER, so it is safe to run again.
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

/* =====================================================================
   Security and company settings
   ===================================================================== */
/* ==== Login_ValidateUser ==== */
-- Checks a username/password. Passwords are stored as SHA-256 of (salt + password).
CREATE OR ALTER PROCEDURE dbo.Login_ValidateUser
(
    @Username  varchar(50),
    @Password  varchar(100)
)
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @UserId int, @IsBlocked bit, @Status tinyint, @LoginPermission bit;

    SELECT
        @UserId          = ID,
        @IsBlocked       = ISNULL(IsBlocked, 0),
        @Status          = ISNULL(Status, 0),
        @LoginPermission = ISNULL([Login], 0)
    FROM dbo.User_Setup
    WHERE UserName = @Username
      AND [Password] = CONVERT(varchar(64), HASHBYTES('SHA2_256', PasswordSalt + @Password), 2);

    IF @UserId IS NULL
    BEGIN
        UPDATE dbo.User_Setup
           SET FailedLoginCount = ISNULL(FailedLoginCount, 0) + 1,
               LastFailedLoginDate = GETDATE()
         WHERE UserName = @Username;

        SELECT -1 AS StatusCode, 'Invalid Username or Password' AS Message;
        RETURN;
    END

    IF @IsBlocked = 1
    BEGIN
        SELECT -2 AS StatusCode, 'User Is Blocked' AS Message;
        RETURN;
    END

    IF @Status = 0
    BEGIN
        SELECT -3 AS StatusCode, 'User Is Inactive' AS Message;
        RETURN;
    END

    IF @LoginPermission = 0
    BEGIN
        SELECT -4 AS StatusCode, 'Login Permission Denied' AS Message;
        RETURN;
    END

    UPDATE dbo.User_Setup
       SET LastLoginTime = GETDATE(), FailedLoginCount = 0
     WHERE ID = @UserId;

    SELECT
        1 AS StatusCode,
        'Login Successful' AS Message,
        U.ID,
        U.UserName,
        U.FullName,
        U.CompanyID,
        U.BusinessID,
        U.DomainID,
        U.EmailAddress,
        ISNULL(U.RoleID, 0)       AS RoleID,
        ISNULL(R.RoleName, '')    AS RoleName
    FROM dbo.User_Setup U
    LEFT JOIN dbo.SEC_Role R ON R.RoleID = U.RoleID
    WHERE U.ID = @UserId;
END
GO

/* ==== USP_User_SetPassword ==== */
-- Sets a new random salt and stores the hash of the given password.
CREATE OR ALTER PROCEDURE dbo.USP_User_SetPassword
(
    @UserID    int,
    @Password  varchar(100)
)
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Salt varchar(64) = CONVERT(varchar(64), HASHBYTES('SHA2_256', CAST(NEWID() AS varchar(36))), 2);

    UPDATE dbo.User_Setup
       SET PasswordSalt = @Salt,
           [Password]   = CONVERT(varchar(64), HASHBYTES('SHA2_256', @Salt + @Password), 2)
     WHERE ID = @UserID;
END
GO

/* ==== USP_CompanySettings_Get ==== */
CREATE OR ALTER PROCEDURE dbo.USP_CompanySettings_Get
AS
BEGIN
    SET NOCOUNT ON;
    SELECT TOP 1 Id, CompanyName, ShortName, Address, Phone, Email, Website,
                 LogoPath, Currency, UpdatedAt
    FROM dbo.CompanySettings
    WHERE Id = 1;
END
GO

/* ==== USP_CompanySettings_Save ==== */
-- @LogoPath NULL keeps the current logo.
CREATE OR ALTER PROCEDURE dbo.USP_CompanySettings_Save
(
    @CompanyName  nvarchar(200),
    @ShortName    nvarchar(20),
    @Address      nvarchar(500) = NULL,
    @Phone        nvarchar(50)  = NULL,
    @Email        nvarchar(150) = NULL,
    @Website      nvarchar(200) = NULL,
    @LogoPath     nvarchar(300) = NULL,
    @Currency     nvarchar(10),
    @UpdatedBy    int = NULL
)
AS
BEGIN
    SET NOCOUNT ON;

    IF NOT EXISTS (SELECT 1 FROM dbo.CompanySettings WHERE Id = 1)
        INSERT INTO dbo.CompanySettings (Id, CompanyName, ShortName, Currency)
        VALUES (1, @CompanyName, @ShortName, @Currency);

    UPDATE dbo.CompanySettings
       SET CompanyName = @CompanyName,
           ShortName   = @ShortName,
           Address     = @Address,
           Phone       = @Phone,
           Email       = @Email,
           Website     = @Website,
           LogoPath    = ISNULL(@LogoPath, LogoPath),
           Currency    = @Currency,
           UpdatedAt   = GETDATE(),
           UpdatedBy   = @UpdatedBy
     WHERE Id = 1;

    -- keep the default company entity name in step with the branding
    UPDATE dbo.Company_Setup SET CompanyName = LEFT(@CompanyName, 200), Address = LEFT(@Address, 500)
     WHERE CompanyID = 1;
END
GO

/* =====================================================================
   Functions, procurement, inventory, production and report procedures
   ===================================================================== */

/* ==== FN_INV_AvgRate ==== */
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

/* ==== FN_INV_Stock ==== */
/* ---------- 9. Functions ---------- */
CREATE OR ALTER FUNCTION dbo.FN_INV_Stock (@ItemID int, @WarehouseID int)
RETURNS decimal(18,4)
AS
BEGIN
    RETURN ISNULL((SELECT SUM(TransactionQty) FROM dbo.StockTransaction
                   WHERE ItemID = @ItemID AND WarehouseID = @WarehouseID AND ISNULL(Status,1) = 1), 0);
END
GO

/* ==== USP_INV_NextDocNo ==== */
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

/* ==== SP_PO_Save ==== */
-- Saves a purchase order from selected requisition lines.
-- Each PO line is linked to exactly the requisition line it came from (the same
-- item may appear from several requisitions). Validates supplier, quantities and
-- the open requisition balance; all-or-nothing.
CREATE OR ALTER PROCEDURE dbo.SP_PO_Save
    @PONo           VARCHAR(50),
    @PODate         DATETIME,
    @SupplierID     BIGINT,
    @CurrencyID     BIGINT,
    @PaymentTermID  INT,
    @PaymentModeID  INT,
    @POTypeID       INT,
    @Remarks        VARCHAR(500),
    @CreatedBy      INT,
    @XmlData        XML
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @Temp TABLE
    (
        RowNo        INT IDENTITY(1,1),
        ReqID        BIGINT,
        ReqDetailID  BIGINT,
        ItemID       INT,
        UnitID       INT,
        POQty        DECIMAL(18,4),
        Rate         DECIMAL(18,4)
    );

    INSERT INTO @Temp (ReqID, ReqDetailID, ItemID, UnitID, POQty, Rate)
    SELECT
        X.value('(ReqID)[1]',       'BIGINT'),
        X.value('(ReqDetailID)[1]', 'BIGINT'),
        X.value('(ItemID)[1]',      'INT'),
        X.value('(UnitID)[1]',      'INT'),
        X.value('(POQty)[1]',       'DECIMAL(18,4)'),
        X.value('(Rate)[1]',        'DECIMAL(18,4)')
    FROM @XmlData.nodes('/NewDataSet/Row') AS T(X);

    /* ---------- validation (THROW 50001 = message for the user) ---------- */
    IF ISNULL(@SupplierID, 0) <= 0 OR NOT EXISTS (SELECT 1 FROM dbo.Supplier_Setup WHERE SupplierID = @SupplierID)
        THROW 50001, 'Please select a supplier.', 1;

    IF NOT EXISTS (SELECT 1 FROM @Temp)
        THROW 50001, 'Please select at least one item.', 1;

    IF EXISTS (SELECT 1 FROM @Temp WHERE ISNULL(POQty, 0) <= 0)
        THROW 50001, 'PO quantity must be greater than zero.', 1;

    IF EXISTS (SELECT 1 FROM @Temp WHERE ISNULL(Rate, 0) < 0)
        THROW 50001, 'Rate cannot be negative.', 1;

    IF EXISTS (SELECT 1 FROM @Temp t WHERE NOT EXISTS (SELECT 1 FROM dbo.Item_Setup i WHERE i.ID = t.ItemID))
        THROW 50001, 'One of the items is not valid.', 1;

    -- every PO line must come from a purchase requisition line (never a material
    -- requisition MR-...) and order the same item
    IF EXISTS (SELECT 1 FROM @Temp t
               LEFT JOIN dbo.RequisitionDetail RD ON RD.ID = t.ReqDetailID
               LEFT JOIN dbo.Requisition R ON R.ID = RD.ReqID
               WHERE RD.ID IS NULL OR ISNULL(R.ReqNo, '') LIKE 'MR-%' OR RD.ItemID <> t.ItemID)
        THROW 50001, 'One of the lines does not belong to an open purchase requisition. Please reload and try again.', 1;

    -- requisition id and unit come from the requisition line, not from the browser
    UPDATE t SET ReqID = RD.ReqID, UnitID = RD.UnitID
    FROM @Temp t JOIN dbo.RequisitionDetail RD ON RD.ID = t.ReqDetailID;

    BEGIN TRAN;

    -- open balance per requisition line (locked so two POs cannot both take it)
    IF EXISTS
    (
        SELECT 1
        FROM (SELECT ReqDetailID, SUM(POQty) AS Q FROM @Temp WHERE ISNULL(ReqDetailID, 0) > 0 GROUP BY ReqDetailID) t
        JOIN dbo.RequisitionDetail RD WITH (UPDLOCK, HOLDLOCK) ON RD.ID = t.ReqDetailID
        OUTER APPLY
        (
            SELECT SUM(POR.Utilization) AS Ordered
            FROM dbo.PODetailRequisition POR
            JOIN dbo.PODetail PD ON PD.PODetailID = POR.PODetailID
            JOIN dbo.POMaster PM ON PM.POID = PD.POID
            WHERE POR.ReqDetailID = RD.ID
              AND ISNULL(PM.Status, '') <> 'Rejected'
        ) O
        WHERE t.Q > RD.Quantity - ISNULL(O.Ordered, 0)
    )
        THROW 50001, 'PO quantity exceeds the open requisition balance. Please reload and try again.', 1;

    DECLARE @POID BIGINT;

    INSERT INTO dbo.POMaster
        (PONo, PODate, SupplierID, CurrencyID, PaymentTermID, PaymentModeID, POTypeID,
         Remarks, TotalAmount, Status, POCreatedBy, CreationDate)
    VALUES
        (@PONo, @PODate, @SupplierID, @CurrencyID, @PaymentTermID, @PaymentModeID, @POTypeID,
         @Remarks, (SELECT SUM(POQty * ISNULL(Rate, 0)) FROM @Temp), 'Pending', @CreatedBy, GETDATE());

    SET @POID = SCOPE_IDENTITY();

    -- MERGE (instead of INSERT ... SELECT) so OUTPUT can return the source row:
    -- this keeps a one-to-one link between PO line and requisition line.
    DECLARE @Map TABLE (PODetailID BIGINT, ReqID BIGINT, ReqDetailID BIGINT, POQty DECIMAL(18,4));

    MERGE INTO dbo.PODetail AS tgt
    USING @Temp AS src ON 1 = 0
    WHEN NOT MATCHED THEN
        INSERT (POID, ItemID, UnitID, POQty, Rate, Amount)
        VALUES (@POID, src.ItemID, src.UnitID, src.POQty, ISNULL(src.Rate, 0), src.POQty * ISNULL(src.Rate, 0))
    OUTPUT inserted.PODetailID, src.ReqID, src.ReqDetailID, src.POQty INTO @Map;

    INSERT INTO dbo.PODetailRequisition (PODetailID, ReqDetailID, ReqQuantity, ReqID, Utilization, POID)
    SELECT PODetailID, ReqDetailID, POQty, ReqID, POQty, @POID
    FROM @Map
    WHERE ISNULL(ReqDetailID, 0) > 0;

    COMMIT;

    SELECT @POID AS NewPOID;
END
GO


/* ==== SP_PO_Sheet_Get ==== */
-- Purchase order print sheet. LEFT JOINs so a PO without currency / term / mode /
-- type still prints; the approver is empty until the PO is approved.
CREATE OR ALTER PROCEDURE dbo.SP_PO_Sheet_Get
(
    @POID BIGINT
)
AS
BEGIN
    SET NOCOUNT ON;

    SELECT
        POM.POID                       AS '@POID',
        POM.PONo                       AS '@PONO',
        POM.PODate                     AS '@PODate',
        ISNULL(COMS.CompanyName, '')   AS '@Companyname',
        ISNULL(SS.SupplierName, '')    AS '@SupplierName',
        ISNULL(CS.ShortName, '')       AS '@Currency',
        ISNULL(PT.PTDescription, '')   AS '@PaymentTerm',
        ISNULL(PM.PMDescription, '')   AS '@PaymentMode',
        ISNULL(POT.Name, '')           AS '@POType',
        ISNULL(US.FullName, US.UserName) AS '@CreatedBy',
        ISNULL(POM.Remarks, '')        AS '@Remarks',
        ISNULL(USA.FullName, '')       AS '@ApprovalName',
        ISNULL(POM.Status, '')         AS '@Status',
        ISNULL(COMS.Address, '')       AS '@CompanyAddress',
        ISNULL(SS.Address, '')         AS '@SupplierAddress',
        (
            SELECT
                POD.PODetailID         AS '@PODetailID',
                ISS.ItemName           AS '@ItemName',
                IU.UnitName            AS '@Unit',
                POD.POQty              AS '@POQty',
                POD.Rate               AS '@Rate',
                POD.Amount             AS '@Amount'
            FROM dbo.PODetail POD
            INNER JOIN dbo.Item_Setup ISS ON ISS.ID = POD.ItemID
            LEFT JOIN dbo.Item_Unit IU    ON IU.Id = POD.UnitID
            WHERE POD.POID = @POID
            ORDER BY POD.PODetailID
            FOR XML PATH('Detail'), TYPE
        )
    FROM dbo.POMaster POM
    INNER JOIN dbo.Supplier_Setup SS     ON SS.SupplierID = POM.SupplierID
    OUTER APPLY (SELECT TOP 1 C.CompanyName, C.Address
                 FROM dbo.Company_Setup C
                 WHERE C.CompanyID = COALESCE(SS.CompanyID, POM.CompanyID, C.CompanyID)
                 ORDER BY C.CompanyID) COMS
    LEFT JOIN dbo.tbl_Currency_Setup CS  ON CS.ID = POM.CurrencyID
    LEFT JOIN dbo.CMBL_PaymentTerm PT    ON PT.PTID = POM.PaymentTermID
    LEFT JOIN dbo.CMBL_PaymentMode PM    ON PM.PMID = POM.PaymentModeID
    LEFT JOIN dbo.CMBL_POType POT        ON POT.PoTypeId = POM.POTypeID
    LEFT JOIN dbo.User_Setup US          ON US.ID = POM.POCreatedBy
    LEFT JOIN dbo.User_Setup USA         ON USA.ID = POM.ApprovedBy
    WHERE POM.POID = @POID
    FOR XML PATH('Master'), ROOT('Root'), TYPE;
END
GO


/* ==== SP_Requisition_Sheet_Get ==== */
-- Requisition print sheet. One header row per requisition (company of the
-- requisition's warehouse, falling back to the first company).
CREATE OR ALTER PROCEDURE dbo.SP_Requisition_Sheet_Get
(
    @ReqID BIGINT
)
AS
BEGIN
    SET NOCOUNT ON;

    SELECT
        R.ID                           AS '@ReqID',
        R.ReqNo                        AS '@ReqNo',
        R.ReqDate                      AS '@ReqDate',
        ISNULL(CS.CompanyName, '')     AS '@CompanyName',
        ISNULL(CS.Address, '')         AS '@CompanyAddress',
        ISNULL(WS.WarehouseName, '')   AS '@WarehouseName',
        ISNULL(R.Remarks, '')          AS '@Remarks',
        ISNULL(US.FullName, ISNULL(US.UserName, '')) AS '@CreatedBy',
        R.CreationDate                 AS '@CreationDate',
        (
            SELECT
                RD.ID                  AS '@ReqDetailID',
                ISM.ItemName           AS '@ItemName',
                IU.UnitName            AS '@Unit',
                RD.Quantity            AS '@Quantity',
                ISNULL(RD.Remarks, '') AS '@Remarks'
            FROM dbo.RequisitionDetail RD
            INNER JOIN dbo.Item_Setup ISM ON ISM.ID = RD.ItemID
            LEFT JOIN dbo.Item_Unit IU    ON IU.Id = RD.UnitID
            WHERE RD.ReqID = R.ID
            ORDER BY RD.ID
            FOR XML PATH('Detail'), TYPE
        )
    FROM dbo.Requisition R
    LEFT JOIN dbo.Warehouse_Setup WS ON WS.ID = R.WarehouseID
    LEFT JOIN dbo.User_Setup US      ON US.ID = R.CreatedBy
    OUTER APPLY (SELECT TOP 1 C.CompanyName, C.Address
                 FROM dbo.Company_Setup C
                 WHERE C.CompanyID = COALESCE(WS.CompanyID, R.CompanyID, C.CompanyID)
                 ORDER BY C.CompanyID) CS
    WHERE R.ID = @ReqID
    FOR XML PATH('Master'), ROOT('Root'), TYPE;
END
GO


/* ==== USP_Dashboard_GetData ==== */
CREATE OR ALTER PROCEDURE dbo.USP_Dashboard_GetData
(
    @CompanyID BIGINT   = 0,
    @FromDate  DATETIME = NULL,
    @ToDate    DATETIME = NULL
)
AS
BEGIN
    SET NOCOUNT ON;
    SET TRANSACTION ISOLATION LEVEL READ UNCOMMITTED;

    /* ---------- Period defaults: year to date ---------- */
    IF @ToDate IS NULL
        SET @ToDate = CAST(GETDATE() AS DATE);

    IF @FromDate IS NULL
        SET @FromDate = DATEFROMPARTS(YEAR(@ToDate), 1, 1);

    DECLARE @From DATE = CAST(@FromDate AS DATE);
    DECLARE @To   DATE = CAST(@ToDate   AS DATE);
    DECLARE @ToExclusive DATETIME = DATEADD(DAY, 1, CAST(@To AS DATETIME));

    /* ---------- Working sets ---------- */

    -- PO header with value, scoped to company via supplier
    DECLARE @PO TABLE
    (
        POID BIGINT PRIMARY KEY, PONo VARCHAR(100), PODate DATETIME,
        SupplierID BIGINT, SupplierName VARCHAR(500), Status VARCHAR(50),
        POQty DECIMAL(18,4), POValue DECIMAL(18,4), CreationDate DATETIME
    );

    INSERT INTO @PO
    SELECT
        POM.POID, POM.PONo, POM.PODate, POM.SupplierID, SS.SupplierName,
        ISNULL(POM.Status, 'Pending'),
        ISNULL(D.POQty, 0), ISNULL(D.POValue, 0), POM.CreationDate
    FROM POMaster POM
    LEFT JOIN Supplier_Setup SS ON SS.SupplierID = POM.SupplierID
    OUTER APPLY
    (
        SELECT SUM(PD.POQty) AS POQty, SUM(PD.POQty * PD.Rate) AS POValue
        FROM PODetail PD
        WHERE PD.POID = POM.POID
    ) D
    WHERE (@CompanyID = 0 OR ISNULL(SS.CompanyID, POM.CompanyID) = @CompanyID);

    -- Received quantity per PO
    DECLARE @POReceived TABLE (POID BIGINT PRIMARY KEY, ReceivedQty DECIMAL(18,4));

    INSERT INTO @POReceived
    SELECT PD.POID, SUM(GD.ReceiveQty)
    FROM GRNDetail GD
    INNER JOIN PODetail PD ON PD.PODetailID = GD.PODetailID
    GROUP BY PD.POID;

    -- Requisition lines with ordered / balance quantity
    DECLARE @ReqLine TABLE
    (
        ReqDetailID BIGINT PRIMARY KEY, ReqID BIGINT, ReqNo VARCHAR(100),
        ReqDate DATETIME, WarehouseName VARCHAR(500),
        ReqQty DECIMAL(18,4), OrderedQty DECIMAL(18,4), BalanceQty DECIMAL(18,4)
    );

    INSERT INTO @ReqLine
    SELECT
        RD.ID, R.ID, R.ReqNo, R.ReqDate, W.WarehouseName,
        RD.Quantity,
        ISNULL(O.OrderedQty, 0),
        RD.Quantity - ISNULL(O.OrderedQty, 0)
    FROM RequisitionDetail RD
    INNER JOIN Requisition R ON R.ID = RD.ReqID
    LEFT JOIN Warehouse_Setup W ON W.ID = R.WarehouseID
    OUTER APPLY
    (
        -- quantity on rejected POs goes back to the requisition
        SELECT SUM(POR.Utilization) AS OrderedQty
        FROM PODetailRequisition POR
        INNER JOIN PODetail PD ON PD.PODetailID = POR.PODetailID
        INNER JOIN POMaster PM ON PM.POID = PD.POID
        WHERE POR.ReqDetailID = RD.ID
          AND ISNULL(PM.Status, '') <> 'Rejected'
    ) O
    WHERE (@CompanyID = 0 OR ISNULL(R.CompanyID, @CompanyID) = @CompanyID)
      AND ISNULL(R.ReqNo, '') NOT LIKE 'MR-%';   -- material requisitions (store issue) never go to purchase

    -- GRN header with qty / value
    DECLARE @GRN TABLE
    (
        GRNID BIGINT PRIMARY KEY, GRNNo VARCHAR(100), GRNDate DATETIME,
        POID BIGINT, SupplierID BIGINT, Status VARCHAR(50),
        ReceiveQty DECIMAL(18,4), GRNValue DECIMAL(18,4)
    );

    INSERT INTO @GRN
    SELECT
        GM.GRNID, GM.GRNNo, GM.GRNDate, GM.POID, GM.SupplierID,
        ISNULL(GM.Status, 'Pending'),
        ISNULL(D.Qty, 0), ISNULL(D.Amt, 0)
    FROM GRNMaster GM
    OUTER APPLY
    (
        -- GRN rate is sometimes saved as 0: fall back to the PO line rate
        SELECT SUM(GD.ReceiveQty) AS Qty,
               SUM(CASE WHEN ISNULL(GD.Amount, 0) <> 0 THEN GD.Amount
                        ELSE GD.ReceiveQty *
                             COALESCE(NULLIF(GD.Rate, 0), PD.Rate, 0) END) AS Amt
        FROM GRNDetail GD
        LEFT JOIN PODetail PD ON PD.PODetailID = GD.PODetailID
        WHERE GD.GRNID = GM.GRNID
    ) D
    WHERE (@CompanyID = 0 OR ISNULL(GM.CompanyID, @CompanyID) = @CompanyID);

    -- Current stock per item
    -- Stock Issue (DocumentTypeID 23) reduces stock; all other document
    -- types (GRN, transfer-in, adjustment, opening) are taken with their sign.
    DECLARE @Stock TABLE
    (
        ItemID INT PRIMARY KEY, ItemName VARCHAR(500), CategoryName VARCHAR(500),
        UnitName VARCHAR(200), OpeningStock DECIMAL(18,4), MovementQty DECIMAL(18,4),
        CurrentStock DECIMAL(18,4), ReOrderLevel DECIMAL(18,4), MinimumStock DECIMAL(18,4)
    );

    INSERT INTO @Stock
    SELECT
        I.ID, I.ItemName, C.CategoryName, U.UnitName,
        ISNULL(I.OpeningStock, 0),
        ISNULL(M.Qty, 0),
        ISNULL(I.OpeningStock, 0) + ISNULL(M.Qty, 0),
        ISNULL(I.ReOrderLevel, 0),
        ISNULL(I.MinimumStock, 0)
    FROM Item_Setup I
    LEFT JOIN Item_Category C ON C.ID = I.CategoryID
    LEFT JOIN Item_Unit U ON U.Id = I.UnitID
    OUTER APPLY
    (
        SELECT SUM(CASE WHEN ST.DocumentTypeID = 23
                        THEN -ABS(ST.TransactionQty)
                        ELSE ST.TransactionQty END) AS Qty
        FROM StockTransaction ST
        WHERE ST.ItemID = I.ID
          AND ISNULL(ST.Status, 1) = 1
          AND (@CompanyID = 0 OR ISNULL(ST.CompanyID, @CompanyID) = @CompanyID)
    ) M
    WHERE ISNULL(I.Status, 1) = 1;

    /* =========================================================
       1. KPI SUMMARY
       ========================================================= */
    SELECT
        -- Requisition
        (SELECT COUNT(*) FROM Requisition R
          WHERE R.ReqDate >= @From AND R.ReqDate < @ToExclusive
            AND ISNULL(R.ReqNo, '') NOT LIKE 'MR-%'
            AND (@CompanyID = 0 OR ISNULL(R.CompanyID, @CompanyID) = @CompanyID))
                                                            AS TotalRequisition,
        (SELECT COUNT(DISTINCT ReqID) FROM @ReqLine WHERE BalanceQty > 0)
                                                            AS PendingRequisition,
        (SELECT COUNT(*) FROM @ReqLine WHERE BalanceQty > 0)
                                                            AS PendingRequisitionLines,
        -- Purchase order
        (SELECT COUNT(*) FROM @PO WHERE PODate >= @From AND PODate < @ToExclusive)
                                                            AS TotalPO,
        (SELECT ISNULL(SUM(POValue), 0) FROM @PO
          WHERE PODate >= @From AND PODate < @ToExclusive AND Status <> 'Rejected')
                                                            AS TotalPOValue,
        (SELECT COUNT(*) FROM @PO WHERE Status = 'Pending') AS PendingPOApproval,
        (SELECT ISNULL(SUM(POValue), 0) FROM @PO WHERE Status = 'Pending')
                                                            AS PendingPOApprovalValue,
        (SELECT COUNT(*) FROM @PO
          WHERE Status = 'Approved' AND PODate >= @From AND PODate < @ToExclusive)
                                                            AS ApprovedPO,
        (SELECT COUNT(*) FROM @PO
          WHERE Status = 'Rejected' AND PODate >= @From AND PODate < @ToExclusive)
                                                            AS RejectedPO,
        -- Goods receiving
        (SELECT COUNT(*) FROM @PO P
           LEFT JOIN @POReceived R ON R.POID = P.POID
          WHERE P.Status = 'Approved' AND P.POQty - ISNULL(R.ReceivedQty, 0) > 0)
                                                            AS PendingGRNPO,
        (SELECT ISNULL(SUM(P.POQty - ISNULL(R.ReceivedQty, 0)), 0) FROM @PO P
           LEFT JOIN @POReceived R ON R.POID = P.POID
          WHERE P.Status = 'Approved' AND P.POQty - ISNULL(R.ReceivedQty, 0) > 0)
                                                            AS PendingGRNQty,
        (SELECT COUNT(*) FROM @GRN WHERE GRNDate >= @From AND GRNDate < @ToExclusive)
                                                            AS TotalGRN,
        (SELECT ISNULL(SUM(GRNValue), 0) FROM @GRN
          WHERE GRNDate >= @From AND GRNDate < @ToExclusive) AS TotalGRNValue,
        (SELECT ISNULL(SUM(ReceiveQty), 0) FROM @GRN
          WHERE GRNDate >= @From AND GRNDate < @ToExclusive) AS TotalReceivedQty,
        -- Master data / stock
        (SELECT COUNT(*) FROM Supplier_Setup S
          WHERE ISNULL(S.IsActive, 1) = 1
            AND (@CompanyID = 0 OR ISNULL(S.CompanyID, @CompanyID) = @CompanyID))
                                                            AS ActiveSupplier,
        (SELECT COUNT(*) FROM @Stock)                       AS ActiveItem,
        (SELECT COUNT(*) FROM @Stock
          WHERE ReOrderLevel > 0 AND CurrentStock <= ReOrderLevel)
                                                            AS LowStockItem,
        (SELECT COUNT(*) FROM Buyer_Setup)                  AS TotalBuyer,
        @From                                               AS FromDate,
        @To                                                 AS ToDate;

    /* =========================================================
       2. MONTHLY TREND (12 months ending @To)
       ========================================================= */
    ;WITH Months AS
    (
        SELECT 0 AS N, DATEFROMPARTS(YEAR(@To), MONTH(@To), 1) AS MonthStart
        UNION ALL
        SELECT N + 1, DATEADD(MONTH, -1, MonthStart) FROM Months WHERE N < 11
    )
    SELECT
        M.MonthStart,
        LEFT(DATENAME(MONTH, M.MonthStart), 3) + ' ' +
            RIGHT(CAST(YEAR(M.MonthStart) AS VARCHAR(4)), 2) AS MonthLabel,
        (SELECT COUNT(*) FROM Requisition R
          WHERE R.ReqDate >= M.MonthStart AND R.ReqDate < DATEADD(MONTH, 1, M.MonthStart)
            AND ISNULL(R.ReqNo, '') NOT LIKE 'MR-%'
            AND (@CompanyID = 0 OR ISNULL(R.CompanyID, @CompanyID) = @CompanyID))
                                                            AS RequisitionCount,
        (SELECT COUNT(*) FROM @PO P
          WHERE P.PODate >= M.MonthStart AND P.PODate < DATEADD(MONTH, 1, M.MonthStart))
                                                            AS POCount,
        (SELECT ISNULL(SUM(P.POValue), 0) FROM @PO P
          WHERE P.Status <> 'Rejected'
            AND P.PODate >= M.MonthStart AND P.PODate < DATEADD(MONTH, 1, M.MonthStart))
                                                            AS POValue,
        (SELECT COUNT(*) FROM @GRN G
          WHERE G.GRNDate >= M.MonthStart AND G.GRNDate < DATEADD(MONTH, 1, M.MonthStart))
                                                            AS GRNCount,
        (SELECT ISNULL(SUM(G.GRNValue), 0) FROM @GRN G
          WHERE G.GRNDate >= M.MonthStart AND G.GRNDate < DATEADD(MONTH, 1, M.MonthStart))
                                                            AS GRNValue
    FROM Months M
    ORDER BY M.MonthStart;

    /* =========================================================
       3. PO STATUS BREAKDOWN (period)
       ========================================================= */
    SELECT
        Status,
        COUNT(*)                AS POCount,
        ISNULL(SUM(POValue), 0) AS POValue
    FROM @PO
    WHERE PODate >= @From AND PODate < @ToExclusive
    GROUP BY Status
    ORDER BY CASE Status WHEN 'Approved' THEN 1 WHEN 'Pending' THEN 2
                         WHEN 'Rejected' THEN 3 ELSE 4 END;

    /* =========================================================
       4. TOP 5 SUPPLIERS BY PO VALUE (period)
       ========================================================= */
    SELECT TOP 5
        P.SupplierID,
        ISNULL(P.SupplierName, 'Unknown')  AS SupplierName,
        COUNT(*)                           AS POCount,
        SUM(P.POValue)                     AS POValue,
        ISNULL((SELECT SUM(G.GRNValue) FROM @GRN G
                 WHERE G.SupplierID = P.SupplierID
                   AND G.GRNDate >= @From AND G.GRNDate < @ToExclusive), 0)
                                           AS ReceivedValue
    FROM @PO P
    WHERE P.Status <> 'Rejected'
      AND P.PODate >= @From AND P.PODate < @ToExclusive
    GROUP BY P.SupplierID, P.SupplierName
    ORDER BY SUM(P.POValue) DESC;

    /* =========================================================
       5. POs WAITING FOR APPROVAL (oldest first)
       ========================================================= */
    SELECT TOP 8
        P.POID, P.PONo, P.PODate, P.SupplierName, P.POValue,
        ISNULL(U.FullName, U.UserName)                    AS CreatedBy,
        DATEDIFF(DAY, ISNULL(P.CreationDate, P.PODate), GETDATE()) AS DaysPending
    FROM @PO P
    INNER JOIN POMaster POM ON POM.POID = P.POID
    LEFT JOIN User_Setup U ON U.ID = POM.POCreatedBy
    WHERE P.Status = 'Pending'
    ORDER BY P.PODate, P.POID;

    /* =========================================================
       6. REQUISITIONS WAITING FOR PO
       ========================================================= */
    SELECT TOP 8
        ReqID, ReqNo, ReqDate, WarehouseName,
        COUNT(*)        AS OpenLines,
        SUM(ReqQty)     AS ReqQty,
        SUM(OrderedQty) AS OrderedQty,
        SUM(BalanceQty) AS BalanceQty,
        DATEDIFF(DAY, ReqDate, GETDATE()) AS DaysPending
    FROM @ReqLine
    WHERE BalanceQty > 0
    GROUP BY ReqID, ReqNo, ReqDate, WarehouseName
    ORDER BY ReqDate, ReqID;

    /* =========================================================
       7. APPROVED POs WAITING FOR GOODS RECEIPT
       ========================================================= */
    SELECT TOP 8
        P.POID, P.PONo, P.PODate, P.SupplierName,
        P.POQty,
        ISNULL(R.ReceivedQty, 0)               AS ReceivedQty,
        P.POQty - ISNULL(R.ReceivedQty, 0)     AS BalanceQty,
        CASE WHEN P.POQty = 0 THEN 0
             ELSE CAST(ISNULL(R.ReceivedQty, 0) * 100.0 / P.POQty AS DECIMAL(9,1))
        END                                    AS ReceivedPercent
    FROM @PO P
    LEFT JOIN @POReceived R ON R.POID = P.POID
    WHERE P.Status = 'Approved'
      AND P.POQty - ISNULL(R.ReceivedQty, 0) > 0
    ORDER BY P.PODate, P.POID;

    /* =========================================================
       8. ITEM STOCK POSITION (lowest cover first)
       ========================================================= */
    SELECT TOP 10
        ItemID, ItemName, CategoryName, UnitName,
        OpeningStock, MovementQty, CurrentStock, ReOrderLevel, MinimumStock,
        CASE
            WHEN CurrentStock <= MinimumStock AND MinimumStock > 0 THEN 'Critical'
            WHEN CurrentStock <= ReOrderLevel AND ReOrderLevel > 0 THEN 'Reorder'
            ELSE 'OK'
        END AS StockStatus
    FROM @Stock
    ORDER BY
        CASE WHEN ReOrderLevel > 0 THEN CurrentStock / ReOrderLevel ELSE 999999 END,
        ItemName;

    /* =========================================================
       9. LATEST GRNs
       ========================================================= */
    SELECT TOP 8
        G.GRNID, G.GRNNo, G.GRNDate,
        P.PONo,
        ISNULL(S.SupplierName, P.SupplierName) AS SupplierName,
        G.ReceiveQty, G.GRNValue, G.Status
    FROM @GRN G
    LEFT JOIN @PO P ON P.POID = G.POID
    LEFT JOIN Supplier_Setup S ON S.SupplierID = G.SupplierID
    ORDER BY G.GRNDate DESC, G.GRNID DESC;
END
GO

/* ==== USP_GRN_GetPOData ==== */
CREATE OR ALTER PROCEDURE USP_GRN_GetPOData  
(  
@POID BIGINT  
)  
AS  
BEGIN  
  
  
SET NOCOUNT ON;  
  
SELECT  
  
    PM.POID                  AS '@POID',  
    PM.PONo                  AS '@PONo',  
    PM.PODate                AS '@PODate',  
    PM.SupplierID            AS '@SupplierID',  
    SS.SupplierName          AS '@SupplierName',
	 SS.Prefix				 AS '@SupplierPrefix',  
  
    R.WarehouseID            AS '@WarehouseID',  
    WS.WarehouseName         AS '@WarehouseName',  
  
    (  
        SELECT  
  
            PD.PODetailID     AS '@PODetailID',  
            PD.ItemID         AS '@ItemID',  
            ISM.ItemName      AS '@ItemName',  
            PD.UnitID         AS '@UnitID',  
            IU.UnitName       AS '@UnitName',  
  
            PD.POQty          AS '@POQty',  
  
            ISNULL  
            (  
                (  
                    SELECT  
                        SUM(GD.ReceiveQty)  
                    FROM GRNDetail GD  
                    WHERE GD.PODetailID =  
                          PD.PODetailID  
                ),  
                0  
            )                AS '@PreviousReceivedQty',  
  
            PD.POQty  
            -  
            ISNULL  
            (  
                (  
                    SELECT  
                        SUM(GD.ReceiveQty)  
                    FROM GRNDetail GD  
                    WHERE GD.PODetailID =  
                          PD.PODetailID  
                ),  
                0  
            )                AS '@BalanceQty',  
  
            PD.Rate           AS '@Rate'  
  
        FROM PODetail PD  
  
        INNER JOIN Item_Setup ISM  
            ON PD.ItemID =  
               ISM.ID  
  
        INNER JOIN Item_Unit IU  
            ON PD.UnitID =  
               IU.ID  
  
        WHERE PD.POID =  
              PM.POID  
  
        FOR XML PATH('Detail'),  
        TYPE  
    )  
  
FROM POMaster PM  
  
INNER JOIN Supplier_Setup SS  
    ON PM.SupplierID =  
       SS.SupplierID  
  
LEFT JOIN PODetailRequisition PDR  
    ON PDR.PODetailID =  
       (  
            SELECT TOP 1  
                PODetailID  
            FROM PODetail  
            WHERE POID = PM.POID  
       )  
  
LEFT JOIN Requisition R  
    ON PDR.ReqID =  
       R.ID  
  
LEFT JOIN Warehouse_Setup WS  
    ON R.WarehouseID =  
       WS.ID  
  
WHERE PM.POID = @POID  
  
FOR XML PATH('Master'),  
ROOT('Root');  
  
  
END
GO

/* ==== USP_GRN_Report ==== */
CREATE OR ALTER PROCEDURE USP_GRN_Report
(
    @GRNID BIGINT
)
AS
BEGIN

SET NOCOUNT ON

SELECT

    GM.GRNID          AS '@GRNID',
    GM.GRNNo          AS '@GRNNo',
    GM.GRNDate        AS '@GRNDate',

    PM.PONo           AS '@PONo',

    SS.SupplierName   AS '@SupplierName',

    GM.VehicleNo      AS '@VehicleNo',
    GM.ChallanNo      AS '@ChallanNo',
    GM.InvoiceNo      AS '@InvoiceNo',
    GM.Remarks        AS '@Remarks',

(
    SELECT

        IM.ItemName         AS '@ItemName',

        IU.UnitName         AS '@UnitName',

        GD.ReceiveQty       AS '@ReceiveQty',

        GD.Rate             AS '@Rate',

        GD.Amount           AS '@Amount',

        GD.LotNo            AS '@LotNo',

        GD.BatchNo          AS '@BatchNo'

    FROM GRNDetail GD

        INNER JOIN Item_Setup IM
            ON IM.ID = GD.ItemID

        INNER JOIN Item_Unit IU
            ON IU.Id = GD.UnitID

    WHERE GD.GRNID = GM.GRNID

    FOR XML PATH('Detail'),
            TYPE
)

FROM GRNMaster GM

    INNER JOIN POMaster PM
        ON PM.POID = GM.POID

    INNER JOIN Supplier_Setup SS
        ON SS.SupplierID = GM.SupplierID

WHERE GM.GRNID = @GRNID

FOR XML PATH('Master'),
        ROOT('Root')
END
GO

/* ==== USP_GRN_Report_Search ==== */
CREATE OR ALTER PROC USP_GRN_Report_Search
(
    @GRNNo VARCHAR(50)='',
    @PONo VARCHAR(50)='',
    @FromDate DATETIME=NULL,
    @ToDate DATETIME=NULL
)
AS
BEGIN

SET NOCOUNT ON

SELECT

GM.GRNID              AS '@GRNID',

GM.GRNNo              AS '@GRNNo',

GM.GRNDate            AS '@GRNDate',

PM.PONo               AS '@PONo',

SS.SupplierName       AS '@SupplierName',

GM.VehicleNo          AS '@VehicleNo',

GM.ChallanNo          AS '@ChallanNo',

GM.InvoiceNo          AS '@InvoiceNo',

SUM(GD.ReceiveQty)    AS '@ReceiveQty',

SUM(GD.Amount)        AS '@Amount'

FROM GRNMaster GM

INNER JOIN POMaster PM
ON GM.POID=PM.POID

INNER JOIN Supplier_Setup SS
ON SS.SupplierID=GM.SupplierID

INNER JOIN GRNDetail GD
ON GD.GRNID=GM.GRNID

WHERE

(@GRNNo=''
OR GM.GRNNo LIKE '%'+@GRNNo+'%')

AND

(@PONo=''
OR PM.PONo LIKE '%'+@PONo+'%')

AND

(
@FromDate IS NULL
OR
GM.GRNDate>=@FromDate
)

AND

(
@ToDate IS NULL
OR
GM.GRNDate<=@ToDate
)

GROUP BY

GM.GRNID,
GM.GRNNo,
GM.GRNDate,
PM.PONo,
SS.SupplierName,
GM.VehicleNo,
GM.ChallanNo,
GM.InvoiceNo

ORDER BY
GM.GRNID DESC

FOR XML PATH('GRN'),
ROOT('Root')

END
GO

/* ==== USP_GRN_Save ==== */
-- Goods Receive Note against an APPROVED purchase order.
-- Item, unit, PO quantity and rate are taken from the PO line on the server
-- (never from the browser), so GRN value and stock valuation are correct.
-- Balance check runs inside the transaction with locks (no double receipt).
CREATE OR ALTER PROCEDURE dbo.USP_GRN_Save
(
    @XML XML
)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @POID bigint       = @XML.value('(/Root/Master/@POID)[1]', 'bigint');
    DECLARE @GRNDate datetime  = ISNULL(@XML.value('(/Root/Master/@GRNDate)[1]', 'datetime'), CAST(GETDATE() AS date));
    DECLARE @WarehouseID int   = NULLIF(@XML.value('(/Root/Master/@WarehouseID)[1]', 'int'), 0);
    DECLARE @CreatedBy int     = @XML.value('(/Root/Master/@CreatedBy)[1]', 'int');
    DECLARE @CompanyID bigint  = NULLIF(@XML.value('(/Root/Master/@CompanyID)[1]', 'bigint'), 0);
    DECLARE @BusinessID int    = NULLIF(@XML.value('(/Root/Master/@BusinessID)[1]', 'int'), 0);

    DECLARE @GRN TABLE
    (
        PODetailID BIGINT,
        ReceiveQty NUMERIC(18,4),
        BatchNo    VARCHAR(50),
        LotNo      VARCHAR(50)
    );

    INSERT INTO @GRN (PODetailID, ReceiveQty, BatchNo, LotNo)
    SELECT
        D.value('@PODetailID', 'BIGINT'),
        D.value('@ReceiveQty', 'NUMERIC(18,4)'),
        NULLIF(LTRIM(RTRIM(D.value('@BatchNo', 'VARCHAR(50)'))), ''),
        NULLIF(LTRIM(RTRIM(D.value('@LotNo',   'VARCHAR(50)'))), '')
    FROM @XML.nodes('/Root/Master/Detail') A(D);

    /* ---------- validation ---------- */
    DECLARE @POStatus varchar(50), @SupplierID bigint, @POWarehouse int;
    SELECT @POStatus = Status, @SupplierID = SupplierID, @POWarehouse = WarehouseID
    FROM dbo.POMaster WHERE POID = @POID;

    IF @SupplierID IS NULL
        THROW 50001, 'Purchase order not found.', 1;

    IF ISNULL(@POStatus, '') <> 'Approved'
        THROW 50001, 'Goods can only be received against an approved purchase order.', 1;

    IF NOT EXISTS (SELECT 1 FROM @GRN)
        THROW 50001, 'Enter a receive quantity for at least one item.', 1;

    IF EXISTS (SELECT 1 FROM @GRN WHERE ISNULL(ReceiveQty, 0) <= 0)
        THROW 50001, 'Receive Qty must be greater than zero.', 1;

    IF EXISTS (SELECT 1 FROM @GRN WHERE BatchNo IS NULL)
        THROW 50001, 'Batch No Required', 1;

    IF EXISTS (SELECT 1 FROM @GRN WHERE LotNo IS NULL)
        THROW 50001, 'Lot No Required', 1;

    IF EXISTS (SELECT PODetailID FROM @GRN GROUP BY PODetailID HAVING COUNT(*) > 1)
        THROW 50001, 'The same PO line was entered more than once.', 1;

    IF EXISTS (SELECT 1 FROM @GRN G LEFT JOIN dbo.PODetail PD ON PD.PODetailID = G.PODetailID AND PD.POID = @POID
               WHERE PD.PODetailID IS NULL)
        THROW 50001, 'An item line does not belong to this purchase order.', 1;

    -- receiving warehouse: from the form, else the PO's warehouse
    SET @WarehouseID = COALESCE(@WarehouseID, @POWarehouse);
    IF @WarehouseID IS NULL OR NOT EXISTS (SELECT 1 FROM dbo.Warehouse_Setup WHERE ID = @WarehouseID)
        THROW 50001, 'Receiving warehouse is not set for this purchase order.', 1;

    BEGIN TRAN;

    IF EXISTS
    (
        SELECT 1
        FROM @GRN G
        JOIN dbo.PODetail PD WITH (UPDLOCK, HOLDLOCK) ON PD.PODetailID = G.PODetailID
        OUTER APPLY (SELECT ISNULL(SUM(GD.ReceiveQty), 0) AS ReceivedQty
                     FROM dbo.GRNDetail GD WITH (UPDLOCK, HOLDLOCK)
                     WHERE GD.PODetailID = PD.PODetailID) R
        WHERE G.ReceiveQty > ISNULL(PD.POQty, 0) - R.ReceivedQty
    )
        THROW 50001, 'Receive Qty exceeds current balance qty', 1;

    DECLARE @GRNID BIGINT;

    INSERT INTO dbo.GRNMaster
        (GRNNo, GRNDate, POID, SupplierID, VehicleNo, ChallanNo, InvoiceNo, Remarks,
         WarehouseID, CreatedBy, CreationDate, CompanyID, BusinessID, Status)
    SELECT
        M.value('@GRNNo', 'varchar(50)'),
        @GRNDate,
        @POID,
        @SupplierID,
        M.value('@VehicleNo', 'varchar(50)'),
        M.value('@ChallanNo', 'varchar(100)'),
        M.value('@InvoiceNo', 'varchar(100)'),
        M.value('@Remarks',   'varchar(500)'),
        @WarehouseID,
        @CreatedBy,
        GETDATE(),
        @CompanyID,
        @BusinessID,
        'Pending'
    FROM @XML.nodes('/Root/Master') A(M);

    SET @GRNID = SCOPE_IDENTITY();

    INSERT INTO dbo.GRNDetail
        (GRNID, PODetailID, ItemID, UnitID, POQty, PreviousReceivedQty, ReceiveQty, Rate, Amount, LotNo, BatchNo)
    SELECT
        @GRNID,
        PD.PODetailID,
        PD.ItemID,
        PD.UnitID,
        PD.POQty,
        ISNULL(R.ReceivedQty, 0),
        G.ReceiveQty,
        ISNULL(PD.Rate, 0),
        G.ReceiveQty * ISNULL(PD.Rate, 0),
        G.LotNo,
        G.BatchNo
    FROM @GRN G
    JOIN dbo.PODetail PD ON PD.PODetailID = G.PODetailID
    OUTER APPLY (SELECT SUM(GD.ReceiveQty) AS ReceivedQty FROM dbo.GRNDetail GD
                 WHERE GD.PODetailID = PD.PODetailID) R;

    INSERT INTO dbo.StockTransaction
        (DocumentTypeID, DocumentNo, TransactionDate, DocumentDate, ItemID, SupplierID, UnitID, WarehouseID,
         Rate, TransactionQty, LotNo, BatchNo, Status, CompanyID, BusinessID, CreatedBy, CreationDate)
    SELECT
        22, @GRNID, GETDATE(), @GRNDate, GD.ItemID, @SupplierID, GD.UnitID, @WarehouseID,
        GD.Rate, GD.ReceiveQty, GD.LotNo, GD.BatchNo, 1, @CompanyID, @BusinessID, @CreatedBy, GETDATE()
    FROM dbo.GRNDetail GD
    WHERE GD.GRNID = @GRNID;

    COMMIT;

    SELECT @GRNID AS GRNID;
END
GO


/* ==== USP_INV_Adjustment_Save ==== */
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

/* ==== USP_INV_Dashboard ==== */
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
           (SELECT COUNT(*) FROM dbo.Requisition WHERE Status='Pending' AND ReqNo LIKE 'MR-%') AS PendingMR,
           (SELECT COUNT(*) FROM dbo.Requisition WHERE Status IN ('Approved','Partially Issued') AND ReqNo LIKE 'MR-%') AS AwaitingIssueMR,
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

/* ==== USP_INV_Issue_Save ==== */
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
            -- only material requisitions (MR-...) are issued from store; purchase requisitions go to PO
            SELECT @rs = Status, @rwo = WorkOrderID FROM dbo.Requisition WITH (UPDLOCK) WHERE ID = @ReqID AND ReqNo LIKE 'MR-%';
            IF @rs IS NULL THROW 50001, 'Requisition not found.', 1;
            IF @rs NOT IN ('Approved','Partially Issued') THROW 50001, 'Requisition must be Approved before issue.', 1;
            IF EXISTS (SELECT 1 FROM @Lines WHERE RefID IS NULL) THROW 50001, 'Every line must reference a requisition line.', 1;
            -- two lines on the same requisition line would each pass the balance check below
            IF EXISTS (SELECT 1 FROM @Lines GROUP BY RefID HAVING COUNT(*) > 1) THROW 50001, 'The same requisition line was entered more than once.', 1;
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

/* ==== USP_INV_LowStock ==== */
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

/* ==== USP_INV_MR_Approve ==== */
/* ---------- 13. Material Requisition: approval ---------- */
CREATE OR ALTER PROCEDURE dbo.USP_INV_MR_Approve
    @ReqID bigint, @Action varchar(20), @UserID int, @Remarks varchar(500) = NULL
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    BEGIN TRY
        IF ISNULL(@Action,'') NOT IN ('Approved','Rejected') THROW 50001, 'Invalid action.', 1;
        IF @Action = 'Rejected' AND LTRIM(RTRIM(ISNULL(@Remarks,''))) = '' THROW 50001, 'Rejection reason is required.', 1;
        BEGIN TRAN;
        DECLARE @st varchar(50), @creator int;
        SELECT @st = Status, @creator = CreatedBy FROM dbo.Requisition WITH (UPDLOCK) WHERE ID = @ReqID AND ReqNo LIKE 'MR-%';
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

/* ==== USP_INV_MR_Report ==== */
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
    WHERE r.ReqNo LIKE 'MR-%'
      AND (@FromDate IS NULL OR r.ReqDate >= @FromDate)
      AND (@ToDate IS NULL OR r.ReqDate < DATEADD(DAY,1,@ToDate))
      AND (@Status IS NULL OR @Status = '' OR r.Status = @Status)
      AND (@WarehouseID IS NULL OR @WarehouseID = 0 OR r.WarehouseID = @WarehouseID)
      AND (@WorkOrderID IS NULL OR @WorkOrderID = 0 OR r.WorkOrderID = @WorkOrderID)
    ORDER BY r.ReqDate DESC, r.ID DESC, i.ItemName;
END
GO

/* ==== USP_INV_MR_Save ==== */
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
            -- a purchase requisition (REQ-...) must never be edited from here (its lines may be on a PO)
            SELECT @st = Status FROM dbo.Requisition WITH (UPDLOCK) WHERE ID = @ReqID AND ReqNo LIKE 'MR-%';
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


/* ==== USP_INV_PV_Post ==== */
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

/* ==== USP_INV_PV_Save ==== */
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

/* ==== USP_INV_StockLedger ==== */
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

/* ==== USP_INV_StockSummary ==== */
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

/* ==== USP_INV_StockValuation ==== */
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

/* ==== USP_INV_Transfer_Save ==== */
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

/* ==== USP_INV_WO_Save ==== */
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

/* ==== USP_PO_PendingApproval ==== */
-- POs waiting for approval. @CompanyID = 0 means all companies.
CREATE OR ALTER PROCEDURE dbo.USP_PO_PendingApproval
(
    @CompanyID INT = 0
)
AS
BEGIN
    SET NOCOUNT ON;

    SELECT
        POM.POID                         AS '@POID',
        POM.PONo                         AS '@PONo',
        POM.PODate                       AS '@PODate',
        ISNULL(SS.SupplierName, '')      AS '@SupplierName',
        ISNULL((SELECT SUM(PD.POQty * PD.Rate) FROM dbo.PODetail PD WHERE PD.POID = POM.POID), 0)
                                         AS '@TotalAmount',
        ISNULL(US.FullName, ISNULL(US.UserName, '')) AS '@CreatedBy',
        POM.CreationDate                 AS '@CreationDate'
    FROM dbo.POMaster POM
    INNER JOIN dbo.Supplier_Setup SS ON SS.SupplierID = POM.SupplierID
    LEFT JOIN dbo.User_Setup US      ON US.ID = POM.POCreatedBy
    WHERE POM.Status = 'Pending'
      AND (ISNULL(@CompanyID, 0) = 0 OR ISNULL(SS.CompanyID, @CompanyID) = @CompanyID)
    ORDER BY POM.POID DESC
    FOR XML PATH('PO'), ROOT('Root'), TYPE;
END
GO


/* ==== USP_PO_PendingForGRN ==== */
CREATE OR ALTER PROCEDURE USP_PO_PendingForGRN  
(  
   @PONo VARCHAR(50)='',
@SupplierID BIGINT=0,
@CompanyID BIGINT=0,
@FromDate DATETIME=NULL,
@ToDate DATETIME=NULL 
)  
AS  
BEGIN  
    SET NOCOUNT ON;    
    
    SELECT    
    
        POM.POID              AS '@POID',    
    
        POM.PONo              AS '@PONo',    
    
        POM.PODate            AS '@PODate',    
    
        SS.SupplierName       AS '@SupplierName',    
    
        ISNULL(SUM(POD.POQty),0)    
                             AS '@TotalPOQty',    
    
        ISNULL    
        (    
            (    
                SELECT    
                    SUM(GD.ReceiveQty)    
    
                FROM GRNDetail GD    
    
                INNER JOIN PODetail PD2    
                    ON PD2.PODetailID =    
                       GD.PODetailID    
    
                WHERE PD2.POID =    
                      POM.POID    
            ),    
            0    
        )    
        AS '@ReceivedQty',    
    
        ISNULL(SUM(POD.POQty),0)    
    
        -    
    
        ISNULL    
        (    
            (    
                SELECT    
                    SUM(GD.ReceiveQty)    
    
                FROM GRNDetail GD    
    
                INNER JOIN PODetail PD2    
                    ON PD2.PODetailID =    
                       GD.PODetailID    
    
                WHERE PD2.POID =    
                      POM.POID    
            ),    
            0    
        )    
        AS '@BalanceQty',    
    
        POM.Status    
        AS '@Status'    
    
    FROM POMaster POM    
    
    INNER JOIN Supplier_Setup SS    
        ON SS.SupplierID =    
           POM.SupplierID    
    
    INNER JOIN PODetail POD    
        ON POD.POID =    
           POM.POID    
    
   WHERE  
    POM.Status = 'Approved'  
  
    AND  
    (  
        ISNULL(@PONo,'') = ''  
        OR  
        POM.PONo LIKE '%' + @PONo + '%'  
    )  
  
   AND
(
    @SupplierID = 0
    OR
    SS.SupplierID = @SupplierID
)

AND
(
    @CompanyID = 0
    OR
    SS.CompanyID = @CompanyID
) 
  
    AND  
    (  
        @FromDate IS NULL  
        OR  
        CAST(POM.PODate AS DATE)  
        >= CAST(@FromDate AS DATE)  
    )  
  
    AND  
    (  
        @ToDate IS NULL  
        OR  
        CAST(POM.PODate AS DATE)  
        <= CAST(@ToDate AS DATE)  
    )  
    
    GROUP BY    
    
        POM.POID,    
        POM.PONo,    
        POM.PODate,    
        SS.SupplierName,    
        POM.Status    
    
    HAVING    
    
        (    
            ISNULL(SUM(POD.POQty),0)    
    
            -    
    
            ISNULL    
            (    
                (    
                    SELECT    
                        SUM(GD.ReceiveQty)    
    
                    FROM GRNDetail GD    
    
                    INNER JOIN PODetail PD2    
                        ON PD2.PODetailID =    
                           GD.PODetailID    
    
                    WHERE PD2.POID =    
                          POM.POID    
                ),    
                0    
            )    
        ) > 0    
    
    ORDER BY    
        POM.POID DESC    
    
    FOR XML PATH('PO'),    
    ROOT('Root'),    
    TYPE    
    
END
GO

/* ==== USP_PO_Report ==== */
CREATE OR ALTER PROCEDURE [dbo].[USP_PO_Report]
(
@FromDate DATETIME
, @ToDate DATETIME
, @CompanyID INT
, @SupplierID BIGINT
, @PONo VARCHAR(50)
, @Status VARCHAR(50)
)
AS
BEGIN

SET NOCOUNT ON;

SELECT

    POM.POID                 AS '@POID',
    POM.PONo                 AS '@PONo',
    POM.PODate               AS '@PODate',

    COM.CompanyName          AS '@CompanyName',

    SS.SupplierName          AS '@SupplierName',

    --ISNULL(POM.TotalAmount,0)
    --                         AS '@TotalAmount',
	(Select SUM(pd.POQty * pd.Rate) from PODetail PD where pd.POID=pom.POID)   AS '@TotalAmount',  

    ISNULL(POM.Status,'')
                             AS '@Status',

    US.FullName              AS '@CreatedBy',

    ISNULL(USA.FullName,'')
                             AS '@ApprovedBy'

FROM POMaster POM

INNER JOIN Supplier_Setup SS
    ON SS.SupplierID = POM.SupplierID

INNER JOIN Company_Setup COM
    ON COM.CompanyID = SS.CompanyID

INNER JOIN User_Setup US
    ON US.ID = POM.POCreatedBy

LEFT JOIN User_Setup USA
    ON USA.ID = POM.ApprovedBy

WHERE

    POM.PODate >= @FromDate

    AND

    POM.PODate <
    DATEADD(DAY,1,@ToDate)

    AND
    (
        @CompanyID = 0
        OR
        COM.CompanyID = @CompanyID
    )

    AND
    (
        @SupplierID = 0
        OR
        SS.SupplierID = @SupplierID
    )

    AND
    (
        @PONo = ''
        OR
        POM.PONo LIKE '%'+@PONo+'%'
    )

    AND
    (
        @Status = 'All'
        OR
        POM.Status = @Status
    )

ORDER BY
    POM.POID DESC

FOR XML PATH('PO'),
ROOT('Root'),
TYPE

END
GO

/* ==== USP_PO_UpdateStatus ==== */
-- Approves or rejects a PO. Only a Pending PO can change status, so an approved
-- PO that already has goods received cannot be rejected afterwards.
-- Returns the number of POs actually updated (0 or 1).
CREATE OR ALTER PROCEDURE dbo.USP_PO_UpdateStatus
(
    @POID        BIGINT,
    @Status      VARCHAR(50),
    @ApprovedBy  INT,
    @Remarks     VARCHAR(500)
)
AS
BEGIN
    SET NOCOUNT ON;

    IF @Status NOT IN ('Approved', 'Rejected')
        THROW 50001, 'Invalid status. Use Approved or Rejected.', 1;

    UPDATE dbo.POMaster
       SET Status          = @Status,
           ApprovedBy      = @ApprovedBy,
           ApprovalDate    = GETDATE(),
           ApprovalRemarks = @Remarks
     WHERE POID = @POID
       AND Status = 'Pending';

    SELECT @@ROWCOUNT AS UpdatedRows;
END
GO


/* ==== USP_Requisition_Report ==== */
CREATE OR ALTER PROCEDURE USP_Requisition_Report
(
      @FromDate DATETIME
    , @ToDate DATETIME
    , @CompanyID INT
    , @WarehouseID INT
    , @ReqNo VARCHAR(50)
    , @Status VARCHAR(50)
)
AS
BEGIN

    SET NOCOUNT ON;

    SELECT

        R.ID                AS '@ReqID',
        R.ReqNo             AS '@ReqNo',
        R.ReqDate           AS '@ReqDate',

        CS.CompanyName      AS '@CompanyName',

        WS.WarehouseName    AS '@WarehouseName',

        R.Status            AS '@Status',

        US.FullName         AS '@CreatedBy',

        R.CreationDate      AS '@CreationDate'

    FROM Requisition R

    INNER JOIN Warehouse_Setup WS
        ON WS.ID = R.WarehouseID

    INNER JOIN Company_Setup CS
        ON CS.CompanyID = WS.CompanyID

    INNER JOIN User_Setup US
        ON US.ID = R.CreatedBy

    WHERE

        R.ReqDate >= @FromDate

        -- purchase requisition report: material requisitions (MR-) belong to the store
        AND ISNULL(R.ReqNo, '') NOT LIKE 'MR-%'

        AND

        R.ReqDate <
        DATEADD(DAY,1,@ToDate)

        AND
        (
            @CompanyID = 0
            OR
            CS.CompanyID = @CompanyID
        )

        AND
        (
            @WarehouseID = 0
            OR
            R.WarehouseID = @WarehouseID
        )

        AND
        (
            @ReqNo = ''
            OR
            R.ReqNo LIKE '%' + @ReqNo + '%'
        )

        AND
        (
            @Status = 'All'
            OR
            R.Status = @Status
        )

    ORDER BY
        R.ID DESC

    FOR XML PATH('Requisition'),
    ROOT('Root'),
    TYPE

END
GO

PRINT N'02_stored_procedures.sql completed.';
GO
