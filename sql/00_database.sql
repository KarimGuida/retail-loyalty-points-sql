/* ============================================================
   00_database.sql
   Purpose: (Optional) create a clean local database for this project.
   Safety: Comment out the DROP section if you don't want to delete an existing DB.
   ============================================================ */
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
