/* ============================================================
   08_reporting_queries.sql
   Purpose: Analytical/reporting queries
   ============================================================ */
USE RetailLoyaltyDB;
GO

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
