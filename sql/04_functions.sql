/* ============================================================
   04_functions.sql
   Purpose: Functions that implement business rules
   ============================================================ */
USE RetailLoyaltyDB;
GO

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
