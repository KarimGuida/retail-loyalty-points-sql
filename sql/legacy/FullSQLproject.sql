/* ============================================================
   0. SETUP: Fresh database for the project
   ============================================================ */

-- 0.1 Drop the database if it already exists
IF DB_ID('RetailLoyaltyDB') IS NOT NULL
BEGIN
    ALTER DATABASE RetailLoyaltyDB 
        SET SINGLE_USER WITH ROLLBACK IMMEDIATE;
    DROP DATABASE RetailLoyaltyDB;
END;
GO

-- 0.2 Create a new clean database
CREATE DATABASE RetailLoyaltyDB;
GO

USE RetailLoyaltyDB;
GO


/* ============================================================
   1. STAGING LAYER: Raw transactional data (cleaned CSV)
   ============================================================ */

-- Staging table mirrors the structure of the cleaned CSV file
CREATE TABLE Stg_RetailTransactions (
    InvoiceNo     INT,
    StockCode     NVARCHAR(50),
    Description   NVARCHAR(255),
    Quantity      INT,
    InvoiceDate   DATETIME,
    UnitPrice     DECIMAL(18, 4),
    CustomerID    INT,
    Country       NVARCHAR(100),
    LineAmount    DECIMAL(18, 4)
);
GO

-- Load cleaned data into the staging table
BULK INSERT Stg_RetailTransactions
FROM 'C:\Data\online_retail_II_cleaned.csv'   -- adjust path if needed
WITH (
    FORMAT   = 'CSV',
    FIRSTROW = 2,
    TABLOCK,
    CODEPAGE = '65001'
);
GO

-- Basic sanity checks on staging data
SELECT TOP 10 * 
FROM Stg_RetailTransactions;

SELECT COUNT(*) AS TotalRowCount
FROM Stg_RetailTransactions;
GO

-- Sanity check: each invoice should belong to a single customer
SELECT 
    InvoiceNo,
    COUNT(DISTINCT CustomerID) AS DistinctCustomers
FROM Stg_RetailTransactions
GROUP BY InvoiceNo
HAVING COUNT(DISTINCT CustomerID) > 1;
GO
-- Expectation: this should return 0 rows (1 customer per invoice).


/* ============================================================
   2. CORE MODEL: Customers, Products, Transactions, Lines
   ============================================================ */

-- 2.1 Customers: one row per customer
CREATE TABLE Customers (
    CustomerID   INT PRIMARY KEY,
    Country      NVARCHAR(100) NOT NULL
);
GO

-- 2.2 Products: one row per StockCode
CREATE TABLE Products (
    ProductID     INT IDENTITY(1,1) PRIMARY KEY,
    StockCode     NVARCHAR(50) NOT NULL UNIQUE,
    Description   NVARCHAR(255) NOT NULL
);
GO

-- 2.3 Transactions: invoice header (one row per invoice/customer)
CREATE TABLE Transactions (
    TransactionID   INT IDENTITY(1,1) PRIMARY KEY,
    InvoiceNo       INT NOT NULL,
    CustomerID      INT NOT NULL,
    InvoiceDate     DATETIME NOT NULL,
    TotalAmount     DECIMAL(18, 4) NOT NULL,
    CONSTRAINT FK_Transactions_Customers 
        FOREIGN KEY (CustomerID) REFERENCES Customers(CustomerID)
);
GO

-- 2.4 TransactionLines: invoice details (one row per line item)
CREATE TABLE TransactionLines (
    TransactionLineID INT IDENTITY(1,1) PRIMARY KEY,
    TransactionID     INT NOT NULL,
    ProductID         INT NOT NULL,
    Quantity          INT NOT NULL,
    UnitPrice         DECIMAL(18, 4) NOT NULL,
    LineAmount        DECIMAL(18, 4) NOT NULL,
    CONSTRAINT FK_TransactionLines_Transactions
        FOREIGN KEY (TransactionID) REFERENCES Transactions(TransactionID),
    CONSTRAINT FK_TransactionLines_Products
        FOREIGN KEY (ProductID) REFERENCES Products(ProductID)
);
GO


/* ------------------------------------------------------------
   2.5 Populate Customers and Products from staging
   ------------------------------------------------------------ */

-- Customers: keep a single country per customer
INSERT INTO Customers (CustomerID, Country)
SELECT 
    CustomerID,
    MAX(Country) AS Country
FROM Stg_RetailTransactions
GROUP BY CustomerID;
GO

SELECT COUNT(*) AS CustomerCount 
FROM Customers;

SELECT COUNT(DISTINCT CustomerID) AS DistinctCustomersInStaging
FROM Stg_RetailTransactions;
GO

-- Products: pick a representative description for each StockCode
INSERT INTO Products (StockCode, Description)
SELECT 
    StockCode,
    MAX(Description) AS Description
FROM Stg_RetailTransactions
GROUP BY StockCode;
GO

SELECT COUNT(*) AS ProductCount 
FROM Products;

SELECT COUNT(DISTINCT StockCode) AS DistinctStockCodes
FROM Stg_RetailTransactions;
GO


/* ------------------------------------------------------------
   2.6 Populate Transactions and TransactionLines
   ------------------------------------------------------------ */

-- One transaction row per invoice/customer
INSERT INTO Transactions (InvoiceNo, CustomerID, InvoiceDate, TotalAmount)
SELECT
    InvoiceNo,
    CustomerID,
    MIN(InvoiceDate) AS InvoiceDate,      -- first timestamp for that invoice
    SUM(LineAmount)  AS TotalAmount
FROM Stg_RetailTransactions
GROUP BY
    InvoiceNo,
    CustomerID;
GO

SELECT COUNT(*) AS TransactionCount 
FROM Transactions;

SELECT TOP 10 * 
FROM Transactions 
ORDER BY TransactionID;
GO

-- Check if any invoice appears more than once
SELECT 
    InvoiceNo, 
    COUNT(*) AS Cnt
FROM Transactions
GROUP BY InvoiceNo
HAVING COUNT(*) > 1;
GO
-- Ideally this returns 0 rows (InvoiceNo is unique here).

-- Transaction lines: one row per staging line, linked to product and transaction
INSERT INTO TransactionLines (
    TransactionID,
    ProductID,
    Quantity,
    UnitPrice,
    LineAmount
)
SELECT
    t.TransactionID,
    p.ProductID,
    s.Quantity,
    s.UnitPrice,
    s.LineAmount
FROM Stg_RetailTransactions s
JOIN Transactions t
    ON s.InvoiceNo  = t.InvoiceNo
   AND s.CustomerID = t.CustomerID
JOIN Products p
    ON s.StockCode = p.StockCode;
GO

-- Ensure we did a 1:1 load from staging into TransactionLines
SELECT COUNT(*) AS StagingRows 
FROM Stg_RetailTransactions;

SELECT COUNT(*) AS LineRows    
FROM TransactionLines;
GO

-- Quick join sample: check that everything lines up as expected
SELECT TOP 10 *
FROM TransactionLines tl
JOIN Transactions t ON tl.TransactionID = t.TransactionID
JOIN Products p     ON tl.ProductID     = p.ProductID;
GO


/* ============================================================
   3. LOYALTY MODEL: Members and Points Ledger
   ============================================================ */

-- 3.1 LoyaltyMembers: one row per enrolled customer
CREATE TABLE LoyaltyMembers (
    LoyaltyMemberID INT IDENTITY(1,1) PRIMARY KEY,
    CustomerID      INT NOT NULL UNIQUE,
    EnrollmentDate  DATE NOT NULL DEFAULT CAST(GETDATE() AS DATE),
    Status          NVARCHAR(20) NOT NULL DEFAULT 'Active',   -- e.g. Active, Suspended
    Tier            NVARCHAR(20) NULL,                        -- placeholder for future tiers
    CONSTRAINT FK_LoyaltyMembers_Customers
        FOREIGN KEY (CustomerID) REFERENCES Customers(CustomerID)
);
GO

-- 3.2 LoyaltyPointsLedger: one row per points movement
CREATE TABLE LoyaltyPointsLedger (
    LedgerID        INT IDENTITY(1,1) PRIMARY KEY,
    LoyaltyMemberID INT NOT NULL,
    TransactionID   INT NULL,           -- NULL for non-purchase movements
    MovementDate    DATETIME NOT NULL DEFAULT GETDATE(),
    Points          INT NOT NULL,       -- positive = earn, negative = redeem
    MovementType    NVARCHAR(20) NOT NULL,  -- 'EARN', 'REDEEM', 'ADJUST'
    Notes           NVARCHAR(255) NULL,
    CONSTRAINT FK_LoyaltyPointsLedger_Member
        FOREIGN KEY (LoyaltyMemberID) REFERENCES LoyaltyMembers(LoyaltyMemberID),
    CONSTRAINT FK_LoyaltyPointsLedger_Transaction
        FOREIGN KEY (TransactionID) REFERENCES Transactions(TransactionID)
);
GO


/* ------------------------------------------------------------
   3.3 Trigger: basic validation of MovementType
   ------------------------------------------------------------ */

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
   4. FUNCTIONS: Business rules
   ============================================================ */

-- 4.1 Scalar function: convert amount into points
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

-- 4.2 Table-valued function: points summary for a single customer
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
   5. INITIAL ENROLMENT
   ============================================================ */

-- Enroll every existing customer in the loyalty program
INSERT INTO LoyaltyMembers (CustomerID)
SELECT CustomerID
FROM Customers;
GO

SELECT TOP 10 * 
FROM LoyaltyMembers;
GO


/* ============================================================
   6. STORED PROCEDURES: Earn and redeem points
   ============================================================ */

-- 6.1 Earn points for a single transaction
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

-- 6.2 One-time batch: award points for all existing transactions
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

-- 6.3 Redeem points for a customer (with balance check)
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

    -- Find the loyalty member row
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

    -- Record redemption as a negative movement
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
   7. INDEXES: Basic performance tuning
   ============================================================ */

-- Transaction-level analytics by customer and date
CREATE INDEX IX_Transactions_CustomerID_InvoiceDate
ON Transactions(CustomerID, InvoiceDate)
INCLUDE (TotalAmount);
GO

-- Speeds up joins from TransactionLines to Transactions
CREATE INDEX IX_TransactionLines_TransactionID
ON TransactionLines(TransactionID);
GO

-- Ledger aggregations by member and date
CREATE INDEX IX_LoyaltyPointsLedger_Member_MovementDate
ON LoyaltyPointsLedger(LoyaltyMemberID, MovementDate)
INCLUDE (Points, MovementType);
GO


/* ============================================================
   8. ANALYTICAL QUERIES: Loyalty and sales insights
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


-- 5) Points redemption rate per customer (redeemed / earned)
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


-- 7) Average basket size (average line count per transaction)
SELECT
    AVG(LineCount) AS AvgLinesPerTransaction
FROM (
    SELECT
        TransactionID,
        COUNT(*) AS LineCount
    FROM TransactionLines
    GROUP BY TransactionID
) x;


-- 8) Repeat purchase rate (customers with 2+ transactions)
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


-- 13) Revenue generated by customers who are loyalty members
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
   9. DEMO BLOCK: Before / After redemption for a real customer
   ============================================================ */

-- Customer with a high points balance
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
