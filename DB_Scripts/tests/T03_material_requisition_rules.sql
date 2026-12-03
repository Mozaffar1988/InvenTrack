/* =====================================================================
   Test T03 - material requisition (MR-) rules. Each case runs in its own
   transaction and is ROLLED BACK.
       sqlcmd -S "localhost\MRR" -E -d InvenTrackDB -i tests\T03_material_requisition_rules.sql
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
DECLARE @purchaseReq bigint = (SELECT TOP 1 ID FROM dbo.Requisition WHERE ReqNo NOT LIKE 'MR-%' AND Status = 'Pending');
DECLARE @otherUser int = (SELECT TOP 1 ID FROM dbo.User_Setup
                          WHERE ID <> ISNULL((SELECT CreatedBy FROM dbo.Requisition WHERE ID = @purchaseReq), 0));
DECLARE @wh int = (SELECT TOP 1 WarehouseID FROM dbo.Requisition WHERE ID = @purchaseReq);
DECLARE @lines dbo.INV_LineType, @id bigint;

-- 1. a purchase requisition (REQ-) must not be approved as a material requisition
BEGIN TRAN;
BEGIN TRY
    EXEC dbo.USP_INV_MR_Approve @ReqID = @purchaseReq, @Action = 'Approved', @UserID = @otherUser;
    INSERT @results VALUES ('MR approval refuses purchase requisition', 'FAIL', 'REQ was approved');
END TRY
BEGIN CATCH
    INSERT @results VALUES ('MR approval refuses purchase requisition', CASE WHEN ERROR_NUMBER() = 50001 THEN 'PASS' ELSE 'FAIL' END, ERROR_MESSAGE());
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;

-- 2. a purchase requisition (REQ-) must not be edited (its lines deleted) from the MR screen
INSERT @lines (ItemID, Qty) SELECT TOP 1 ItemID, 1 FROM dbo.RequisitionDetail WHERE ReqID = @purchaseReq;
BEGIN TRAN;
BEGIN TRY
    EXEC dbo.USP_INV_MR_Save @ReqID = @purchaseReq, @ReqDate = '2026-01-01', @WarehouseID = @wh,
         @UserID = @otherUser, @Lines = @lines, @NewID = @id OUTPUT;
    INSERT @results VALUES ('MR save refuses purchase requisition', 'FAIL', 'REQ was changed');
END TRY
BEGIN CATCH
    INSERT @results VALUES ('MR save refuses purchase requisition', CASE WHEN ERROR_NUMBER() = 50001 THEN 'PASS' ELSE 'FAIL' END, ERROR_MESSAGE());
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;

-- 3. the same MR line twice on one issue must be refused (each line alone fits the balance)
DECLARE @mr bigint, @mrLine bigint, @mrItem int, @mrWh int, @issueLines dbo.INV_LineType;
SELECT TOP 1 @mr = r.ID, @mrLine = d.ID, @mrItem = d.ItemID, @mrWh = r.WarehouseID
FROM dbo.Requisition r JOIN dbo.RequisitionDetail d ON d.ReqID = r.ID
WHERE r.ReqNo LIKE 'MR-%' AND r.Status IN ('Approved','Partially Issued')
  AND d.Quantity - ISNULL(d.IssuedQty,0) >= 2;
INSERT @issueLines (ItemID, Qty, RefID) VALUES (@mrItem, 1, @mrLine), (@mrItem, 1, @mrLine);
IF @mr IS NULL
    INSERT @results VALUES ('Issue refuses duplicate MR line', 'SKIP', 'no open MR line with balance >= 2');
ELSE
BEGIN
    BEGIN TRAN;
    BEGIN TRY
        EXEC dbo.USP_INV_Issue_Save @IssueDate = '2026-01-01', @WarehouseID = @mrWh, @ReqID = @mr,
             @UserID = 1, @Lines = @issueLines, @NewID = @id OUTPUT;
        INSERT @results VALUES ('Issue refuses duplicate MR line', 'FAIL', 'issue was saved');
    END TRY
    BEGIN CATCH
        INSERT @results VALUES ('Issue refuses duplicate MR line', CASE WHEN ERROR_NUMBER() = 50001 THEN 'PASS' ELSE 'FAIL' END, ERROR_MESSAGE());
    END CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
END

SELECT * FROM @results;
GO
SET NOEXEC OFF;
GO
