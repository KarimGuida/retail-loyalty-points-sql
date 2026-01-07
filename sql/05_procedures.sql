/* ============================================================
   05_procedures.sql
   Purpose: Stored procedures for earn/redeem points
   ============================================================ */
USE RetailLoyaltyDB;
GO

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
