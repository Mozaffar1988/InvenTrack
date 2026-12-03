/* =====================================================================
   Test T05 - Item Setup save (same SQL as ItemSetupController.SaveItem):
   opening stock goes to the stock ledger (type 26), Item_Setup.OpeningStock stays 0,
   duplicate item codes are refused. Everything is ROLLED BACK.
       sqlcmd -S "localhost\MRR" -E -d InvenTrackDB -i tests\T05_item_opening_stock.sql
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
DECLARE @sql nvarchar(max) = N'
                SET XACT_ABORT ON;

                IF EXISTS (SELECT 1 FROM Item_Setup WHERE ItemCode = @ItemCode)
                    THROW 50001, ''This item code already exists.'', 1;

                BEGIN TRAN;

                DECLARE @ItemID int;

                INSERT INTO Item_Setup (ItemCode, ItemName, CategoryID, UnitID, OpeningStock, ReOrderLevel,
                                        StockType, Remarks, Status, CreationDate, CreatedBy)
                VALUES (@ItemCode, @ItemName, @CategoryID, @UnitID, 0, 0, NULL, NULL, 1, GETDATE(), @CreatedBy);

                SET @ItemID = SCOPE_IDENTITY();

                IF @OpeningStock > 0
                    INSERT INTO StockTransaction
                        (DocumentTypeID, DocumentNo, TransactionDate, DocumentDate, ItemID, UnitID,
                         WarehouseID, Rate, TransactionQty, Status, CompanyID, BusinessID, CreatedBy, CreationDate)
                    VALUES
                        (26, @ItemID, GETDATE(), GETDATE(), @ItemID, @UnitID,
                         @WarehouseID, 0, @OpeningStock, 1, @CompanyID, @BusinessID, @CreatedBy, GETDATE());

                COMMIT;';
DECLARE @params nvarchar(500) = N'@ItemCode varchar(50), @ItemName varchar(200), @CategoryID int, @UnitID int,
    @OpeningStock decimal(18,4), @WarehouseID int, @CompanyID int, @BusinessID int, @CreatedBy int';
DECLARE @cat int = (SELECT TOP 1 ID FROM dbo.Item_Category), @unit int = (SELECT TOP 1 ID FROM dbo.Item_Unit),
        @wh int = (SELECT TOP 1 ID FROM dbo.Warehouse_Setup), @code varchar(50) = (SELECT TOP 1 ItemCode FROM dbo.Item_Setup);

-- 1. opening stock 25 -> ledger row type 26 in that warehouse, item column stays 0
BEGIN TRAN;
BEGIN TRY
    EXEC sp_executesql @sql, @params, @ItemCode='T05-NEW', @ItemName='T05 item', @CategoryID=@cat, @UnitID=@unit,
         @OpeningStock=25, @WarehouseID=@wh, @CompanyID=1, @BusinessID=1, @CreatedBy=1;
    DECLARE @id int = (SELECT ID FROM dbo.Item_Setup WHERE ItemCode='T05-NEW');
    INSERT @results SELECT 'Opening stock posted to ledger',
           CASE WHEN dbo.FN_INV_Stock(@id, @wh) = 25 AND i.OpeningStock = 0 THEN 'PASS' ELSE 'FAIL' END,
           CONCAT('stock=', dbo.FN_INV_Stock(@id, @wh), ' column=', i.OpeningStock)
    FROM dbo.Item_Setup i WHERE i.ID = @id;
END TRY
BEGIN CATCH
    INSERT @results VALUES ('Opening stock posted to ledger', 'FAIL', ERROR_MESSAGE());
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;

-- 2. duplicate item code refused
BEGIN TRAN;
BEGIN TRY
    EXEC sp_executesql @sql, @params, @ItemCode=@code, @ItemName='dup', @CategoryID=@cat, @UnitID=@unit,
         @OpeningStock=0, @WarehouseID=NULL, @CompanyID=1, @BusinessID=1, @CreatedBy=1;
    INSERT @results VALUES ('Duplicate item code refused', 'FAIL', 'item was saved');
END TRY
BEGIN CATCH
    INSERT @results VALUES ('Duplicate item code refused', CASE WHEN ERROR_NUMBER() = 50001 THEN 'PASS' ELSE 'FAIL' END, ERROR_MESSAGE());
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;

SELECT * FROM @results;
GO
SET NOEXEC OFF;
GO
