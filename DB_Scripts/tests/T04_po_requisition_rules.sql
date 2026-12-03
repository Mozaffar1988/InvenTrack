/* =====================================================================
   Test T04 - SP_PO_Save only accepts purchase requisition lines.
   Each case runs in its own transaction and is ROLLED BACK.
       sqlcmd -S "localhost\MRR" -E -d InvenTrackDB -i tests\T04_po_requisition_rules.sql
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

DECLARE @results TABLE (TestCase varchar(80), Result varchar(10), Detail nvarchar(300));
DECLARE @ret TABLE (ID bigint);
DECLARE @supplier bigint = (SELECT TOP 1 SupplierID FROM dbo.Supplier_Setup);
DECLARE @otherItem int, @xml xml, @id bigint;

-- an open purchase requisition line
DECLARE @reqLine bigint, @reqID bigint, @item int, @unit int;
SELECT TOP 1 @reqLine = RD.ID, @reqID = RD.ReqID, @item = RD.ItemID, @unit = RD.UnitID
FROM dbo.RequisitionDetail RD JOIN dbo.Requisition R ON R.ID = RD.ReqID
WHERE R.ReqNo NOT LIKE 'MR-%'
  AND RD.Quantity > ISNULL((SELECT SUM(POR.Utilization) FROM dbo.PODetailRequisition POR
                            JOIN dbo.PODetail PD ON PD.PODetailID = POR.PODetailID
                            JOIN dbo.POMaster PM ON PM.POID = PD.POID
                            WHERE POR.ReqDetailID = RD.ID AND ISNULL(PM.Status,'') <> 'Rejected'), 0);
SET @otherItem = (SELECT TOP 1 ID FROM dbo.Item_Setup WHERE ID <> @item);

-- a material requisition line
DECLARE @mrLine bigint, @mrID bigint, @mrItem int, @mrUnit int;
SELECT TOP 1 @mrLine = RD.ID, @mrID = RD.ReqID, @mrItem = RD.ItemID, @mrUnit = RD.UnitID
FROM dbo.RequisitionDetail RD JOIN dbo.Requisition R ON R.ID = RD.ReqID WHERE R.ReqNo LIKE 'MR-%';

-- 1. valid PO from a purchase requisition line; wrong ReqID / UnitID from the browser are replaced
SET @xml = (SELECT (SELECT 999999 AS ReqID, @reqLine AS ReqDetailID, @item AS ItemID, 0 AS UnitID, 1 AS POQty, 10 AS Rate
                    FOR XML PATH('Row'), TYPE) FOR XML PATH('NewDataSet'), TYPE);
BEGIN TRAN;
BEGIN TRY
    DELETE @ret; INSERT @ret EXEC dbo.SP_PO_Save @PONo='T04-1', @PODate='2026-01-01', @SupplierID=@supplier, @CurrencyID=NULL,
         @PaymentTermID=NULL, @PaymentModeID=NULL, @POTypeID=NULL, @Remarks='', @CreatedBy=1, @XmlData=@xml;
    SELECT @id = ID FROM @ret;
    INSERT @results SELECT 'Valid PO line uses requisition unit / id',
           CASE WHEN d.UnitID = @unit AND l.ReqID = @reqID THEN 'PASS' ELSE 'FAIL' END,
           CONCAT('unit=', d.UnitID, ' req=', l.ReqID)
    FROM dbo.PODetail d JOIN dbo.PODetailRequisition l ON l.PODetailID = d.PODetailID WHERE d.POID = @id;
END TRY
BEGIN CATCH
    INSERT @results VALUES ('Valid PO line uses requisition unit / id', 'FAIL', ERROR_MESSAGE());
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;

-- 2. a material requisition (MR-) line must not be ordered
SET @xml = (SELECT (SELECT @mrID AS ReqID, @mrLine AS ReqDetailID, @mrItem AS ItemID, @mrUnit AS UnitID, 1 AS POQty, 10 AS Rate
                    FOR XML PATH('Row'), TYPE) FOR XML PATH('NewDataSet'), TYPE);
BEGIN TRAN;
BEGIN TRY
    DELETE @ret; INSERT @ret EXEC dbo.SP_PO_Save @PONo='T04-2', @PODate='2026-01-01', @SupplierID=@supplier, @CurrencyID=NULL,
         @PaymentTermID=NULL, @PaymentModeID=NULL, @POTypeID=NULL, @Remarks='', @CreatedBy=1, @XmlData=@xml;
    INSERT @results VALUES ('PO refuses material requisition line', 'FAIL', 'PO was saved');
END TRY
BEGIN CATCH
    INSERT @results VALUES ('PO refuses material requisition line', CASE WHEN ERROR_NUMBER() = 50001 THEN 'PASS' ELSE 'FAIL' END, ERROR_MESSAGE());
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;

-- 3. a different item than the requisition line must be refused
SET @xml = (SELECT (SELECT @reqID AS ReqID, @reqLine AS ReqDetailID, @otherItem AS ItemID, @unit AS UnitID, 1 AS POQty, 10 AS Rate
                    FOR XML PATH('Row'), TYPE) FOR XML PATH('NewDataSet'), TYPE);
BEGIN TRAN;
BEGIN TRY
    DELETE @ret; INSERT @ret EXEC dbo.SP_PO_Save @PONo='T04-3', @PODate='2026-01-01', @SupplierID=@supplier, @CurrencyID=NULL,
         @PaymentTermID=NULL, @PaymentModeID=NULL, @POTypeID=NULL, @Remarks='', @CreatedBy=1, @XmlData=@xml;
    INSERT @results VALUES ('PO refuses item not on requisition line', 'FAIL', 'PO was saved');
END TRY
BEGIN CATCH
    INSERT @results VALUES ('PO refuses item not on requisition line', CASE WHEN ERROR_NUMBER() = 50001 THEN 'PASS' ELSE 'FAIL' END, ERROR_MESSAGE());
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;

-- 4. a line without a requisition line must be refused
SET @xml = (SELECT (SELECT 0 AS ReqID, 0 AS ReqDetailID, @item AS ItemID, @unit AS UnitID, 1 AS POQty, 10 AS Rate
                    FOR XML PATH('Row'), TYPE) FOR XML PATH('NewDataSet'), TYPE);
BEGIN TRAN;
BEGIN TRY
    DELETE @ret; INSERT @ret EXEC dbo.SP_PO_Save @PONo='T04-4', @PODate='2026-01-01', @SupplierID=@supplier, @CurrencyID=NULL,
         @PaymentTermID=NULL, @PaymentModeID=NULL, @POTypeID=NULL, @Remarks='', @CreatedBy=1, @XmlData=@xml;
    INSERT @results VALUES ('PO refuses line without requisition', 'FAIL', 'PO was saved');
END TRY
BEGIN CATCH
    INSERT @results VALUES ('PO refuses line without requisition', CASE WHEN ERROR_NUMBER() = 50001 THEN 'PASS' ELSE 'FAIL' END, ERROR_MESSAGE());
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;

SELECT * FROM @results;
GO
SET NOEXEC OFF;
GO
