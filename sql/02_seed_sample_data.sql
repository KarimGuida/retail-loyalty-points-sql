/* ============================================================
   02_seed_sample_data.sql
   Purpose: Load a tiny demo dataset.
   Notes: This is NOT the full dataset; it's just enough to run procedures and reporting queries.
   ============================================================ */
USE RetailLoyaltyDB;
GO

-- Customers
INSERT INTO Customers (CustomerID, Country)
VALUES
 (10001, 'United Kingdom'),
 (10002, 'France'),
 (10003, 'Germany');
GO

-- Products
INSERT INTO Products (StockCode, Description, UnitPrice)
VALUES
 ('85123A', 'WHITE HANGING HEART T-LIGHT HOLDER', 2.55),
 ('71053',  'WHITE METAL LANTERN',                3.39),
 ('84406B', 'CREAM CUPID HEARTS COAT HANGER',     2.75);
GO

-- Transactions (invoice header)
INSERT INTO Transactions (InvoiceNo, CustomerID, InvoiceDate, TotalAmount)
VALUES
 (536365, 10001, '2010-12-01T08:26:00', 25.50),
 (536366, 10002, '2010-12-01T08:28:00', 10.17),
 (536367, 10003, '2010-12-01T08:34:00', 11.00);
GO

-- TransactionLines (invoice details)
INSERT INTO TransactionLines (TransactionID, ProductID, Quantity, UnitPrice, LineAmount)
SELECT t.TransactionID, p.ProductID, x.Quantity, x.UnitPrice, CAST(x.Quantity * x.UnitPrice AS DECIMAL(18,4))
FROM (VALUES
 (536365, '85123A', 6, 2.55),
 (536366, '71053',  3, 3.39),
 (536367, '84406B', 4, 2.75)
) x(InvoiceNo, StockCode, Quantity, UnitPrice)
JOIN Transactions t ON t.InvoiceNo = x.InvoiceNo
JOIN Products p ON p.StockCode = x.StockCode;
GO

-- LoyaltyMembers (auto-enroll customers)
INSERT INTO LoyaltyMembers (CustomerID, JoinDate, IsActive)
VALUES
 (10001, '2010-12-01', 1),
 (10002, '2010-12-01', 1),
 (10003, '2010-12-01', 1);
GO
