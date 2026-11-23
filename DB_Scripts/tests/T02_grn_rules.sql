/* =====================================================================
   Test T02 - USP_GRN_Save rules. Each case runs in its own transaction and is ROLLED BACK.
       sqlcmd -S "localhost\MRR" -E -d InvenTrackDB -i tests\T02_grn_rules.sql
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
DECLARE @approvedPO bigint = (SELECT TOP 1 POID FROM dbo.POMaster WHERE Status = 'Approved'
                              AND EXISTS (SELECT 1 FROM dbo.PODetail d
                                          WHERE d.POID = POMaster.POID
                                            AND d.POQty > ISNULL((SELECT SUM(ReceiveQty) FROM dbo.GRNDetail g WHERE g.PODetailID = d.PODetailID), 0)));
DECLARE @pendingPO bigint  = (SELECT TOP 1 POID FROM dbo.POMaster WHERE Status = 'Pending');
DECLARE @line bigint, @bal decimal(18,4), @rate decimal(18,4), @xml xml, @id bigint, @msg nvarchar(2048);

SELECT TOP 1 @line = d.PODetailID, @rate = d.Rate,
       @bal = d.POQty - ISNULL((SELECT SUM(ReceiveQty) FROM dbo.GRNDetail g WHERE g.PODetailID = d.PODetailID), 0)
FROM dbo.PODetail d
WHERE d.POID = @approvedPO
  AND d.POQty > ISNULL((SELECT SUM(ReceiveQty) FROM dbo.GRNDetail g WHERE g.PODetailID = d.PODetailID), 0);

-- 1. valid receipt; browser sends Rate 0 -> must be stored at PO rate
SET @xml = (SELECT 'T02-1' AS '@GRNNo', '2026-01-01' AS '@GRNDate', @approvedPO AS '@POID', 1 AS '@CreatedBy',
                   (SELECT @line AS '@PODetailID', 1 AS '@ReceiveQty', 0 AS '@Rate', 'L1' AS '@LotNo', 'B1' AS '@BatchNo'
                    FOR XML PATH('Detail'), TYPE)
            FOR XML PATH('Master'), ROOT('Root'), TYPE);
BEGIN TRAN;
BEGIN TRY
    DELETE @ret; INSERT @ret EXEC dbo.USP_GRN_Save @XML = @xml; SELECT @id = ID FROM @ret;
    INSERT @results SELECT 'Valid GRN stores PO rate',
           CASE WHEN d.Rate = @rate AND d.Amount = @rate AND st.Rate = @rate THEN 'PASS' ELSE 'FAIL' END,
           CONCAT('rate=', d.Rate, ' expected=', @rate)
    FROM dbo.GRNDetail d JOIN dbo.StockTransaction st ON st.DocumentTypeID = 22 AND st.DocumentNo = d.GRNID
    WHERE d.GRNID = @id;
END TRY
BEGIN CATCH
    INSERT @results VALUES ('Valid GRN stores PO rate', 'FAIL', ERROR_MESSAGE());
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;   -- each case is undone on its own

-- 2. GRN against a pending PO must be refused
SET @xml = (SELECT 'T02-2' AS '@GRNNo', @pendingPO AS '@POID', 1 AS '@CreatedBy',
                   (SELECT TOP 1 PODetailID AS '@PODetailID', 1 AS '@ReceiveQty', 'L' AS '@LotNo', 'B' AS '@BatchNo'
                    FROM dbo.PODetail WHERE POID = @pendingPO FOR XML PATH('Detail'), TYPE)
            FOR XML PATH('Master'), ROOT('Root'), TYPE);
BEGIN TRAN;
BEGIN TRY
    DELETE @ret; INSERT @ret EXEC dbo.USP_GRN_Save @XML = @xml;
    INSERT @results VALUES ('Pending PO refused', 'FAIL', 'GRN was saved');
END TRY
BEGIN CATCH
    INSERT @results VALUES ('Pending PO refused', CASE WHEN ERROR_NUMBER() = 50001 THEN 'PASS' ELSE 'FAIL' END, ERROR_MESSAGE());
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;   -- each case is undone on its own

-- 3. GRN with no lines must be refused
SET @xml = (SELECT 'T02-3' AS '@GRNNo', @approvedPO AS '@POID', 1 AS '@CreatedBy' FOR XML PATH('Master'), ROOT('Root'), TYPE);
BEGIN TRAN;
BEGIN TRY
    DELETE @ret; INSERT @ret EXEC dbo.USP_GRN_Save @XML = @xml;
    INSERT @results VALUES ('Empty GRN refused', 'FAIL', 'GRN was saved');
END TRY
BEGIN CATCH
    INSERT @results VALUES ('Empty GRN refused', CASE WHEN ERROR_NUMBER() = 50001 THEN 'PASS' ELSE 'FAIL' END, ERROR_MESSAGE());
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;   -- each case is undone on its own

-- 4. over-receipt must be refused
SET @xml = (SELECT 'T02-4' AS '@GRNNo', @approvedPO AS '@POID', 1 AS '@CreatedBy',
                   (SELECT @line AS '@PODetailID', @bal + 1000 AS '@ReceiveQty', 'L' AS '@LotNo', 'B' AS '@BatchNo'
                    FOR XML PATH('Detail'), TYPE)
            FOR XML PATH('Master'), ROOT('Root'), TYPE);
BEGIN TRAN;
BEGIN TRY
    DELETE @ret; INSERT @ret EXEC dbo.USP_GRN_Save @XML = @xml;
    INSERT @results VALUES ('Over-receipt refused', 'FAIL', 'GRN was saved');
END TRY
BEGIN CATCH
    INSERT @results VALUES ('Over-receipt refused', CASE WHEN ERROR_NUMBER() = 50001 THEN 'PASS' ELSE 'FAIL' END, ERROR_MESSAGE());
END CATCH
IF @@TRANCOUNT > 0 ROLLBACK;   -- each case is undone on its own

SELECT * FROM @results;

IF @@TRANCOUNT > 0 ROLLBACK;
GO
