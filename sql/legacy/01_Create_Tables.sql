/* ============================================================
   01_Create_Tables.sql
   Purpose: Create database and all tables (staging + core + loyalty)
   ============================================================ */

-- 0. Setup: recreate a clean database
IF DB_ID('RetailLoyaltyDB') IS NOT NULL
BEGIN
    ALTER DATABASE RetailLoyaltyDB 
        SET SINGLE_USER WITH ROLLBACK IMMEDIATE;
    DROP DATABASE RetailLoyaltyDB;
END;
GO

CREATE DATABASE RetailLoyaltyDB;
GO

USE RetailLoyaltyDB;
GO


/* ============================================================
   1. STAGING TABLE
   ============================================================ */

-- Staging table mirrors the cleaned CSV file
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


/* ============================================================
   2. CORE TRANSACTIONAL MODEL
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

-- 2.3 Transactions: invoice header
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

-- 2.4 TransactionLines: invoice details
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


/* ============================================================
   3. LOYALTY MODEL
   ============================================================ */

-- 3.1 LoyaltyMembers: one row per enrolled customer
CREATE TABLE LoyaltyMembers (
    LoyaltyMemberID INT IDENTITY(1,1) PRIMARY KEY,
    CustomerID      INT NOT NULL UNIQUE,
    EnrollmentDate  DATE NOT NULL DEFAULT CAST(GETDATE() AS DATE),
    Status          NVARCHAR(20) NOT NULL DEFAULT 'Active',   -- e.g. Active, Suspended
    Tier            NVARCHAR(20) NULL,                        -- reserved for future tiers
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
