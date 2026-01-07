/* ============================================================
   99_teardown.sql
   Purpose: Clean up objects for local testing.
   ============================================================ */

IF DB_ID('RetailLoyaltyDB') IS NOT NULL
BEGIN
    ALTER DATABASE RetailLoyaltyDB SET SINGLE_USER WITH ROLLBACK IMMEDIATE;
    DROP DATABASE RetailLoyaltyDB;
END;
GO
