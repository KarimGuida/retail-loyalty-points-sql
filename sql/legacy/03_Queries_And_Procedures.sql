/* ============================================================
   03_Queries_And_Procedures.sql
   Purpose: Triggers, functions, procedures, indexes,
            analytical queries, and demo block
   ============================================================ */

USE RetailLoyaltyDB;
GO


/* ============================================================
   1. TRIGGER: Validate MovementType values
   ============================================================ */

CREATE TRIGGER trg_LoyaltyPointsLedger_ValidateMovementType
ON LoyaltyPointsLedger
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    -- Reject any rows with unsupported MovementType values
    IF EXISTS (
        SELECT 1
        FROM inserted i
        WHERE i.MovementType NOT IN ('EARN', 'REDEEM', 'ADJUST')
    )
    BEGIN
        RAISERROR(
            'Invalid MovementType. Allowed values: EARN, REDEEM, ADJUST.', 
            16, 1
        );
        ROLLBACK TRANSACTION;
        RETURN;
    END
END;
GO


/* ============================================================
   2. FUNCTIONS: Business rules
   ============================================================ */

-- 2.1 Scalar function: convert amount into points
CREATE FUNCTION dbo.fn_CalculatePoints
(
    @Amount DECIMAL(18,4)
)
RETURNS INT
AS
BEGIN
    DECLARE @Points INT;

    -- Current rule: 1 point for every 10 units of currency
    SET @Points = FLOOR(@Amount / 10);

    RETURN @Points;
END;
GO

-- 2.2 Table-valued function: points summary for a single customer
CREATE FUNCTION dbo.fn_GetCustomerPointsSummary
(
    @CustomerID INT
)
RETURNS TABLE
AS
RETURN
(
    SELECT
        c.CustomerID,
        c.Country,
        SUM(CASE WHEN l.Points > 0 THEN l.Points ELSE 0 END) AS TotalPointsEarned,
        SUM(CASE WHEN l.Points < 0 THEN -l.Points ELSE 0 END) AS TotalPointsRedeemed,
        SUM(l.Points) AS CurrentPointsBalance
    FROM Customers c
    JOIN LoyaltyMembers m
        ON c.CustomerID = m.CustomerID
    LEFT JOIN LoyaltyPointsLedger l
        ON m.LoyaltyMemberID = l.LoyaltyMemberID
    WHERE c.CustomerID = @CustomerID
    GROUP BY c.CustomerID, c.Country
);
GO


/* ============================================================
   3. STORED PROCEDURES: Earn and redeem points
   ============================================================ */

-- 3.1 Earn points for a single transaction
CREATE PROCEDURE EarnPointsForTransaction
    @TransactionID INT
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @CustomerID      INT;
    DECLARE @LoyaltyMemberID INT;
    DECLARE @TotalAmount     DECIMAL(18,4);
    DECLARE @PointsEarned    INT;

    -- Fetch the transaction
    SELECT 
        @CustomerID  = CustomerID,
        @TotalAmount = TotalAmount
    FROM Transactions
    WHERE TransactionID = @TransactionID;

    IF @CustomerID IS NULL
        RETURN;  -- Transaction not found

    -- Find active loyalty member for this customer
    SELECT @LoyaltyMemberID = LoyaltyMemberID
    FROM LoyaltyMembers
    WHERE CustomerID = @CustomerID
      AND Status = 'Active';

    IF @LoyaltyMemberID IS NULL
        RETURN;  -- Not enrolled or not active

    -- Apply points rule
    SET @PointsEarned = dbo.fn_CalculatePoints(@TotalAmount);

    -- Record the earn movement only if points are non-zero
    IF @PointsEarned > 0
    BEGIN
        INSERT INTO LoyaltyPointsLedger (
            LoyaltyMemberID, TransactionID, MovementDate, 
            Points, MovementType, Notes
        )
        VALUES (
            @LoyaltyMemberID, @TransactionID, GETDATE(), 
            @PointsEarned, 'EARN', 'Points from purchase'
        );
    END
END;
GO


-- 3.2 Redeem points for a customer (with balance check)
CREATE PROCEDURE RedeemPoints
    @CustomerID     INT,
    @PointsToRedeem INT,
    @Success        BIT OUTPUT,
    @Message        NVARCHAR(255) OUTPUT
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @LoyaltyMemberID INT;
    DECLARE @CurrentBalance  INT;

    SET @Success = 0;
    SET @Message = '';

    -- Locate the loyalty member record
    SELECT @LoyaltyMemberID = LoyaltyMemberID
    FROM LoyaltyMembers
    WHERE CustomerID = @CustomerID
      AND Status = 'Active';

    IF @LoyaltyMemberID IS NULL
    BEGIN
        SET @Message = 'Customer not enrolled or not active in loyalty program.';
        RETURN;
    END

    -- Current points balance
    SELECT @CurrentBalance = ISNULL(SUM(Points), 0)
    FROM LoyaltyPointsLedger
    WHERE LoyaltyMemberID = @LoyaltyMemberID;

    -- Check balance before redemption
    IF @CurrentBalance < @PointsToRedeem
    BEGIN
        SET @Message = 'Insufficient points.';
        RETURN;
    END

    -- Record redemption as a negative points movement
    INSERT INTO LoyaltyPointsLedger (
        LoyaltyMemberID, TransactionID, MovementDate, 
        Points, MovementType, Notes
    )
    VALUES (
        @LoyaltyMemberID, NULL, GETDATE(), 
        -@PointsToRedeem, 'REDEEM', 'Points redeemed for reward'
    );

    SET @Success = 1;
    SET @Message = 'Redemption successful.';
END;
GO


/* ============================================================
   4. INITIAL POINTS AWARD (BATCH)
   ============================================================ */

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


/* ============================================================
   5. INDEXES: Support for analytical queries
   ============================================================ */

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


/* ============================================================
   6. ANALYTICAL QUERIES
   ============================================================ */

-- 1) Current points balance per customer
SELECT
    c.CustomerID,
    c.Country,
    SUM(CASE WHEN l.Points > 0 THEN l.Points ELSE 0 END) AS TotalPointsEarned,
    SUM(CASE WHEN l.Points < 0 THEN -l.Points ELSE 0 END) AS TotalPointsRedeemed,
    SUM(l.Points) AS CurrentPointsBalance
FROM LoyaltyPointsLedger l
JOIN LoyaltyMembers m ON l.LoyaltyMemberID = m.LoyaltyMemberID
JOIN Customers c      ON m.CustomerID = c.CustomerID
GROUP BY c.CustomerID, c.Country
ORDER BY CurrentPointsBalance DESC;


-- 2) Monthly points activity: earned vs redeemed
SELECT
    FORMAT(l.MovementDate, 'yyyy-MM') AS YearMonth,
    SUM(CASE WHEN l.Points > 0 THEN l.Points ELSE 0 END) AS PointsEarned,
    SUM(CASE WHEN l.Points < 0 THEN -l.Points ELSE 0 END) AS PointsRedeemed
FROM LoyaltyPointsLedger l
GROUP BY FORMAT(l.MovementDate, 'yyyy-MM')
ORDER BY YearMonth;


-- 3) Top 10 customers by total spend
SELECT TOP 10
    c.CustomerID,
    c.Country,
    SUM(t.TotalAmount) AS TotalSpend
FROM Customers c
JOIN Transactions t ON c.CustomerID = t.CustomerID
GROUP BY c.CustomerID, c.Country
ORDER BY TotalSpend DESC;


-- 4) Top 10 customers by current points balance
SELECT TOP 10
    c.CustomerID,
    c.Country,
    SUM(l.Points) AS CurrentPointsBalance
FROM Customers c
JOIN LoyaltyMembers m ON c.CustomerID = m.CustomerID
JOIN LoyaltyPointsLedger l ON m.LoyaltyMemberID = l.LoyaltyMemberID
GROUP BY c.CustomerID, c.Country
ORDER BY CurrentPointsBalance DESC;


-- 5) Points redemption rate per customer
SELECT
    c.CustomerID,
    c.Country,
    SUM(CASE WHEN l.Points > 0 THEN l.Points ELSE 0 END) AS PointsEarned,
    SUM(CASE WHEN l.Points < 0 THEN -l.Points ELSE 0 END) AS PointsRedeemed,
    CASE 
        WHEN SUM(CASE WHEN l.Points > 0 THEN l.Points ELSE 0 END) = 0 
            THEN 0
        ELSE CAST(SUM(CASE WHEN l.Points < 0 THEN -l.Points ELSE 0 END) AS FLOAT)
             / SUM(CASE WHEN l.Points > 0 THEN l.Points ELSE 0 END)
    END AS RedemptionRate
FROM Customers c
JOIN LoyaltyMembers m ON c.CustomerID = m.CustomerID
JOIN LoyaltyPointsLedger l ON m.LoyaltyMemberID = l.LoyaltyMemberID
GROUP BY c.CustomerID, c.Country;


-- 6) Sales and loyalty points by country
SELECT
    c.Country,
    SUM(t.TotalAmount) AS TotalSales,
    SUM(l.Points)      AS NetPoints,
    SUM(CASE WHEN l.Points > 0 THEN l.Points ELSE 0 END) AS PointsEarned,
    SUM(CASE WHEN l.Points < 0 THEN -l.Points ELSE 0 END) AS PointsRedeemed
FROM Customers c
JOIN Transactions t ON c.CustomerID = t.CustomerID
JOIN LoyaltyMembers m ON c.CustomerID = m.CustomerID
JOIN LoyaltyPointsLedger l ON m.LoyaltyMemberID = l.LoyaltyMemberID
GROUP BY c.Country
ORDER BY TotalSales DESC;


-- 7) Average basket size
SELECT
    AVG(LineCount) AS AvgLinesPerTransaction
FROM (
    SELECT
        TransactionID,
        COUNT(*) AS LineCount
    FROM TransactionLines
    GROUP BY TransactionID
) x;


-- 8) Repeat purchase rate
WITH CustomerTxnCounts AS (
    SELECT
        CustomerID,
        COUNT(*) AS TransactionCount
    FROM Transactions
    GROUP BY CustomerID
)
SELECT
    COUNT(*) AS TotalCustomers,
    SUM(CASE WHEN TransactionCount >= 2 THEN 1 ELSE 0 END) AS RepeatCustomers,
    CAST(SUM(CASE WHEN TransactionCount >= 2 THEN 1 ELSE 0 END) AS FLOAT)
        / COUNT(*) AS RepeatPurchaseRate
FROM CustomerTxnCounts;


-- 9) Recency and frequency per customer
SELECT
    c.CustomerID,
    c.Country,
    MAX(t.InvoiceDate) AS LastPurchaseDate,
    COUNT(t.TransactionID) AS PurchaseFrequency
FROM Customers c
JOIN Transactions t ON c.CustomerID = t.CustomerID
GROUP BY c.CustomerID, c.Country;


-- 10) Revenue and points attributed by product
SELECT
    p.ProductID,
    p.StockCode,
    p.Description,
    SUM(tl.LineAmount) AS TotalRevenue,
    SUM(l.Points)      AS TotalPointsAttributed
FROM Products p
JOIN TransactionLines tl ON p.ProductID = tl.ProductID
JOIN Transactions t      ON tl.TransactionID = t.TransactionID
JOIN LoyaltyMembers m    ON t.CustomerID = m.CustomerID
JOIN LoyaltyPointsLedger l ON m.LoyaltyMemberID = l.LoyaltyMemberID
GROUP BY p.ProductID, p.StockCode, p.Description
ORDER BY TotalRevenue DESC;


-- 11) Inactive loyalty members (no movements in the last N days)
DECLARE @Days INT = 90;

SELECT
    c.CustomerID,
    c.Country,
    MAX(l.MovementDate) AS LastMovement
FROM Customers c
JOIN LoyaltyMembers m ON c.CustomerID = m.CustomerID
LEFT JOIN LoyaltyPointsLedger l ON m.LoyaltyMemberID = l.LoyaltyMemberID
GROUP BY c.CustomerID, c.Country
HAVING MAX(ISNULL(l.MovementDate, '1900-01-01')) < DATEADD(DAY, -@Days, GETDATE());


-- 12) Total outstanding points liability
SELECT
    SUM(CurrentBalance) AS TotalPointsLiability
FROM (
    SELECT
        m.LoyaltyMemberID,
        SUM(l.Points) AS CurrentBalance
    FROM LoyaltyMembers m
    LEFT JOIN LoyaltyPointsLedger l
        ON m.LoyaltyMemberID = l.LoyaltyMemberID
    GROUP BY m.LoyaltyMemberID
) x;


-- 13) Revenue generated by loyalty members
SELECT
    SUM(t.TotalAmount) AS RevenueFromLoyaltyMembers
FROM Transactions t
JOIN LoyaltyMembers m ON t.CustomerID = m.CustomerID;


-- 14) Most common redemption sizes
SELECT TOP 10
    ABS(l.Points) AS RedeemedPoints,
    COUNT(*)      AS RedemptionCount
FROM LoyaltyPointsLedger l
WHERE l.MovementType = 'REDEEM'
GROUP BY ABS(l.Points)
ORDER BY RedemptionCount DESC;


-- 15) Spend vs redeemed points per customer
SELECT
    c.CustomerID,
    SUM(t.TotalAmount) AS TotalSpend,
    SUM(CASE WHEN l.Points < 0 THEN -l.Points ELSE 0 END) AS TotalRedeemedPoints
FROM Customers c
JOIN Transactions t ON c.CustomerID = t.CustomerID
JOIN LoyaltyMembers m ON c.CustomerID = m.CustomerID
LEFT JOIN LoyaltyPointsLedger l ON m.LoyaltyMemberID = l.LoyaltyMemberID
GROUP BY c.CustomerID;
GO


/* ============================================================
   7. DEMO BLOCK: Before / After redemption for a real customer
   ============================================================ */

-- Pick a customer with a visible points balance for the demo
DECLARE @DemoCustomerID INT;

SELECT TOP 1
    @DemoCustomerID = c.CustomerID
FROM Customers c
JOIN LoyaltyMembers m ON c.CustomerID = m.CustomerID
JOIN LoyaltyPointsLedger l ON m.LoyaltyMemberID = l.LoyaltyMemberID
GROUP BY c.CustomerID
ORDER BY SUM(l.Points) DESC;

-- Balance BEFORE redemption
SELECT *
FROM dbo.fn_GetCustomerPointsSummary(@DemoCustomerID);

-- Redeem points
DECLARE @OK  BIT, 
        @Msg NVARCHAR(255);

EXEC RedeemPoints
    @CustomerID     = @DemoCustomerID,
    @PointsToRedeem = 50,
    @Success        = @OK OUTPUT,
    @Message        = @Msg OUTPUT;

SELECT @DemoCustomerID AS DemoCustomerID, @OK AS Success, @Msg AS Message;

-- Balance AFTER redemption
SELECT *
FROM dbo.fn_GetCustomerPointsSummary(@DemoCustomerID);
