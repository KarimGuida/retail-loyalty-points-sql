/* ============================================================
   06_initial_points_award.sql
   Purpose: Batch process to award initial points (if applicable)
   ============================================================ */
USE RetailLoyaltyDB;
GO

-- One-time batch: award points for all existing transactions
DECLARE @TID INT;

DECLARE curTransactions CURSOR FOR
    SELECT TransactionID
    FROM Transactions;

OPEN curTransactions;
FETCH NEXT FROM curTransactions INTO @TID;

WHILE @@FETCH_STATUS = 0
BEGIN
    EXEC EarnPointsForTransaction @TransactionID = @TID;
    FETCH NEXT FROM curTransactions INTO @TID;
END;

CLOSE curTransactions;
DEALLOCATE curTransactions;
GO

SELECT COUNT(*) AS LedgerRowCount
FROM LoyaltyPointsLedger;
GO
