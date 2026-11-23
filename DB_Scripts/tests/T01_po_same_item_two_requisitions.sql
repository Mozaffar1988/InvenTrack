/* =====================================================================
   Test T01 - one PO containing the SAME item from TWO requisitions.
   Expected: each requisition line is linked once, with its own quantity.
   Runs inside a transaction and ROLLS BACK: no data is kept.
       sqlcmd -S "localhost\MRR" -E -d InvenTrackDB -i tests\T01_po_same_item_two_requisitions.sql
   ===================================================================== */
SET NOCOUNT ON;
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO
IF DB_NAME() <> N'InvenTrackDB'
BEGIN
    RAISERROR(N'Wrong database: connect to InvenTrackDB.', 16, 1);
    SET NOEXEC ON;
END
GO

BEGIN TRAN;

DECLARE @item int = (SELECT ID FROM dbo.Item_Setup WHERE ItemCode = 'RM-002');
DECLARE @unit int = (SELECT UnitID FROM dbo.Item_Setup WHERE ID = @item);
DECLARE @wh int   = (SELECT TOP 1 ID FROM dbo.Warehouse_Setup);
DECLARE @usr int  = (SELECT TOP 1 ID FROM dbo.User_Setup);
DECLARE @sup bigint = (SELECT TOP 1 SupplierID FROM dbo.Supplier_Setup);
DECLARE @r1 bigint, @r2 bigint, @d1 bigint, @d2 bigint, @po bigint, @xml xml;
DECLARE @ret TABLE (ID bigint);

INSERT dbo.Requisition (ReqNo, ReqDate, WarehouseID, Status, CreatedBy) VALUES ('T01-A', GETDATE(), @wh, 'Pending', @usr);
SET @r1 = SCOPE_IDENTITY();
INSERT dbo.RequisitionDetail (ReqID, ItemID, UnitID, Quantity) VALUES (@r1, @item, @unit, 100);
SET @d1 = SCOPE_IDENTITY();
INSERT dbo.Requisition (ReqNo, ReqDate, WarehouseID, Status, CreatedBy) VALUES ('T01-B', GETDATE(), @wh, 'Pending', @usr);
SET @r2 = SCOPE_IDENTITY();
INSERT dbo.RequisitionDetail (ReqID, ItemID, UnitID, Quantity) VALUES (@r2, @item, @unit, 40);
SET @d2 = SCOPE_IDENTITY();

SET @xml = (SELECT x.ReqID, x.ReqDetailID, @item AS ItemID, @unit AS UnitID, x.Qty AS POQty,
                   CAST(10 AS decimal(18,4)) AS Rate, x.Qty * 10 AS Amount
            FROM (VALUES (@r1, @d1, CAST(100 AS decimal(18,4))), (@r2, @d2, CAST(40 AS decimal(18,4)))) x(ReqID, ReqDetailID, Qty)
            FOR XML PATH('Row'), ROOT('NewDataSet'), TYPE);

INSERT @ret EXEC dbo.SP_PO_Save @PONo = 'T01-PO', @PODate = '2026-01-01', @SupplierID = @sup, @CurrencyID = 1,
     @PaymentTermID = 1, @PaymentModeID = 1, @POTypeID = 1, @Remarks = '', @CreatedBy = @usr, @XmlData = @xml;
SELECT @po = ID FROM @ret;

SELECT 'Req line' AS Line, RD.ID AS ReqDetailID, RD.Quantity AS Requested,
       ISNULL(SUM(POR.Utilization), 0) AS LinkedAsOrdered, COUNT(POR.ID) AS LinkRows,
       CASE WHEN ISNULL(SUM(POR.Utilization), 0) = RD.Quantity AND COUNT(POR.ID) = 1 THEN 'PASS' ELSE 'FAIL' END AS Result
FROM dbo.RequisitionDetail RD
LEFT JOIN dbo.PODetailRequisition POR ON POR.ReqDetailID = RD.ID
WHERE RD.ID IN (@d1, @d2)
GROUP BY RD.ID, RD.Quantity;

ROLLBACK;
GO
