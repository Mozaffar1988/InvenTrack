/* =====================================================================
   InvenTrack - 00 Create database
   Run ONCE, connected to the master database:
       sqlcmd -S "localhost\MRR" -E -i 00_create_database.sql
   Then run 01, 02 and 03 against InvenTrackDB (see README.md).
   This script never drops anything: it stops if the database exists.
   ===================================================================== */
SET NOCOUNT ON;

IF DB_ID(N'InvenTrackDB') IS NOT NULL
BEGIN
    RAISERROR(N'InvenTrackDB already exists. Nothing was changed. Drop or rename it yourself if you really want a fresh copy.', 16, 1);
    RETURN;
END

CREATE DATABASE InvenTrackDB;
GO

IF DB_ID(N'InvenTrackDB') IS NOT NULL
    PRINT N'InvenTrackDB created.';
GO
