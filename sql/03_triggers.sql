/* ============================================================
   03_triggers.sql
   Purpose: Triggers for data validation
   ============================================================ */
USE RetailLoyaltyDB;
GO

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
