# Data Dictionary (High Level)

## Staging
### `Stg_RetailTransactions`
Raw/cleaned transaction rows loaded from a CSV (one row per invoice line).

## Core
### `Customers`
- `CustomerID` (PK): unique customer identifier
- `Country`: customer country

### `Products`
- `ProductID` (PK)
- `StockCode`: product code
- `Description`: product description
- `UnitPrice`: unit price

### `Transactions`
- `TransactionID` (PK)
- `InvoiceNo`: invoice number
- `CustomerID` (FK -> Customers)
- `InvoiceDate`: invoice timestamp
- `TotalAmount`: invoice total

### `TransactionLines`
- `TransactionLineID` (PK)
- `TransactionID` (FK -> Transactions)
- `ProductID` (FK -> Products)
- `Quantity`
- `UnitPrice`
- `LineAmount`

## Loyalty
### `LoyaltyMembers`
- `LoyaltyMemberID` (PK)
- `CustomerID` (FK -> Customers)
- `JoinDate`
- `IsActive`

### `LoyaltyPointsLedger`
- `LedgerID` (PK)
- `LoyaltyMemberID` (FK -> LoyaltyMembers)
- `TransactionID` (nullable FK -> Transactions)
- `MovementType` (e.g., EARN / REDEEM)
- `Points` (positive earn, negative redeem)
- `MovementDate`
