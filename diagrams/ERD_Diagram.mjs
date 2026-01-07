---
Title: Retail Store Loyalty Program ERD Diagram
---
erDiagram
    Stg_RetailTransactions {
        INT InvoiceNo
        string StockCode
        string Description
        INT Quantity
        datetime InvoiceDate
        decimal UnitPrice
        INT CustomerID
        string Country
        decimal LineAmount
    }

    Customers {
        INT CustomerID PK
        string Country
    }

    Products {
        INT ProductID PK
        string StockCode UK
        string Description
    }

    Transactions {
        INT TransactionID PK
        INT InvoiceNo
        INT CustomerID FK
        datetime InvoiceDate
        decimal TotalAmount
    }

    TransactionLines {
        INT TransactionLineID PK
        INT TransactionID FK
        INT ProductID FK
        INT Quantity
        decimal UnitPrice
        decimal LineAmount
    }

    LoyaltyMembers {
        INT LoyaltyMemberID PK
        INT CustomerID FK
        date EnrollmentDate
        string Status
        string Tier
    }

    LoyaltyPointsLedger {
        INT LedgerID PK
        INT LoyaltyMemberID FK
        INT TransactionID FK
        datetime MovementDate
        INT Points
        string MovementType
        string Notes
    }

    Customers ||--o{ Transactions : "places"
    Transactions ||--o{ TransactionLines : "has"
    Products ||--o{ TransactionLines : "appears in"
    Customers ||--|| LoyaltyMembers : "enrolled as"
    LoyaltyMembers ||--o{ LoyaltyPointsLedger : "has"
    Transactions ||--o{ LoyaltyPointsLedger : "awards points for"