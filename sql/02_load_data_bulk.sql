/* NOTE: BULK INSERT requires a local file path accessible to SQL Server.
   The full dataset is intentionally not committed to GitHub.
   Use sample seed data in 02_seed_sample_data.sql if you just want to run a quick demo.
*/

/* ============================================================
   02_Insert_Data.sql
   Purpose: Load data into staging and populate all tables
   ============================================================ */

USE RetailLoyaltyDB;
GO


/* ============================================================
   1. LOAD CLEANED CSV INTO STAGING
   ============================================================ */

BULK INSERT Stg_RetailTransactions
FROM 'C:\PATH\TO\online_retail_II_cleaned.csv'   -- <-- update path   -- adjust path if needed
WITH (
    FORMAT   = 'CSV',
    FIRSTROW = 2,
    TABLOCK,
    CODEPAGE = '65001'
);
GO

-- Basic checks
SELECT TOP 10 * 
FROM Stg_RetailTransactions;

SELECT COUNT(*) AS TotalRowCount
FROM Stg_RetailTransactions;
GO

-- Confirm that each invoice belongs to a single customer
SELECT 
    InvoiceNo,
    COUNT(DISTINCT CustomerID) AS DistinctCustomers
FROM Stg_RetailTransactions
GROUP BY InvoiceNo
HAVING COUNT(DISTINCT CustomerID) > 1;
GO
-- Expectation: 0 rows returned (1 customer per invoice).


/* ============================================================
   2. POPULATE CORE TABLES
   ============================================================ */

-- 2.1 Customers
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

-- 2.2 Products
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


-- 2.3 Transactions (invoice header)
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


-- 2.4 TransactionLines (invoice details)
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

-- Confirm 1:1 row mapping from staging to TransactionLines
SELECT COUNT(*) AS StagingRows 
FROM Stg_RetailTransactions;

SELECT COUNT(*) AS LineRows    
FROM TransactionLines;
GO

-- Quick sample join to verify everything lines up
SELECT TOP 10 *
FROM TransactionLines tl
JOIN Transactions t ON tl.TransactionID = t.TransactionID
JOIN Products p     ON tl.ProductID     = p.ProductID;
GO


/* ============================================================
   3. INITIALIZE LOYALTY MEMBERS
   ============================================================ */

-- For this project, all customers are enrolled in the loyalty program
INSERT INTO LoyaltyMembers (CustomerID)
SELECT CustomerID
FROM Customers;
GO

SELECT TOP 10 * 
FROM LoyaltyMembers;
GO
