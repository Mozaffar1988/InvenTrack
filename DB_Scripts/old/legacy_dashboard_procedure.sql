/* ARCHIVED - superseded by DB_Scripts/02_stored_procedures.sql (kept for reference only, do not run) */
/* =====================================================================
   USP_Dashboard_GetData
   ---------------------------------------------------------------------
   Purpose : Single round-trip data source for the main ERP dashboard
             (Requisition -> Purchase Order -> GRN -> Stock).
   Returns : 9 result sets, in this order
             1. KPI summary (one row)
             2. Monthly trend (last 12 months ending @ToDate)
             3. PO status breakdown (period)
             4. Top 5 suppliers by PO value (period)
             5. POs waiting for approval (top 8, oldest first)
             6. Requisitions waiting for PO (top 8)
             7. Approved POs waiting for goods receipt (top 8)
             8. Item stock position (lowest cover first)
             9. Latest GRNs (top 8)
   Notes   : @CompanyID = 0 means all companies. PO / Requisition rows
             currently store NULL CompanyID, so company filtering for PO
             goes through Supplier_Setup.CompanyID (same rule as
             USP_PO_PendingApproval), and NULL company is treated as a
             match for Requisitions.
   Example : EXEC USP_Dashboard_GetData @CompanyID = 1
             EXEC USP_Dashboard_GetData 1, '2026-01-01', '2026-12-31'
   ===================================================================== */
IF OBJECT_ID('dbo.USP_Dashboard_GetData', 'P') IS NOT NULL
    DROP PROCEDURE dbo.USP_Dashboard_GetData;
GO

CREATE PROCEDURE dbo.USP_Dashboard_GetData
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
        SELECT SUM(POR.Utilization) AS OrderedQty
        FROM PODetailRequisition POR
        WHERE POR.ReqDetailID = RD.ID
    ) O
    WHERE (@CompanyID = 0 OR ISNULL(R.CompanyID, @CompanyID) = @CompanyID);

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
