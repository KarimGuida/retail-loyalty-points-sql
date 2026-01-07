/* ============================================================
   07_indexes.sql
   Purpose: Indexes to support performance for reporting queries
   ============================================================ */
USE RetailLoyaltyDB;
GO

-- Transaction-level analytics by customer and date
CREATE INDEX IX_Transactions_CustomerID_InvoiceDate
ON Transactions(CustomerID, InvoiceDate)
INCLUDE (TotalAmount);
GO

-- Join performance from TransactionLines to Transactions
CREATE INDEX IX_TransactionLines_TransactionID
ON TransactionLines(TransactionID);
GO

-- Ledger aggregations by member and date
CREATE INDEX IX_LoyaltyPointsLedger_Member_MovementDate
ON LoyaltyPointsLedger(LoyaltyMemberID, MovementDate)
INCLUDE (Points, MovementType);
GO
