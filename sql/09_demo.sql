/* ============================================================
   09_demo.sql
   Purpose: Quick demo sequence
   ============================================================ */
USE RetailLoyaltyDB;
GO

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
