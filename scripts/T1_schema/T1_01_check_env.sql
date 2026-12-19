-- ============================================================
-- T1_01_check_env.sql : check the Oracle environment
-- Run from the project folder: sqlplus / as sysdba
-- then: @scripts\T1_schema\T1_01_check_env.sql
-- ============================================================
SET LINESIZE 200 PAGESIZE 100
COL name FORMAT A30
COL value FORMAT A60

-- Save everything displayed into a log file
SPOOL logs\T1_01_check_env.log

-- Version of the database
SELECT banner FROM v$version;

-- Archive mode and flashback status (needed for restore)
SELECT name, cdb, log_mode, flashback_on FROM v$database;

-- Fast Recovery Area (FRA) location and size
SHOW PARAMETER db_recovery_file_dest

-- Pluggable databases and their state
SHOW PDBS

-- Where the datafiles are stored
SELECT name FROM v$datafile WHERE ROWNUM <= 3;

SPOOL OFF
