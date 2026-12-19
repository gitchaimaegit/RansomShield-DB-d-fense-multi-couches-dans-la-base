-- ============================================================
-- T1_02_config_fra_flashback.sql
-- Configure the Fast Recovery Area and enable Flashback Database
-- Run as SYSDBA in the CDB root (not in the PDB)
-- ============================================================
SET LINESIZE 200 PAGESIZE 100
COL name FORMAT A30
COL value FORMAT A60

SPOOL logs\T1_02_config_fra_flashback.log

-- 1. Size limit of the FRA first (Oracle requires size before location)
ALTER SYSTEM SET db_recovery_file_dest_size = 10G SCOPE=BOTH;

-- 2. Location of the FRA (the folder must already exist)
ALTER SYSTEM SET db_recovery_file_dest = 'C:\app\chaimae\fast_recovery_area' SCOPE=BOTH;

-- 3. How far back Flashback Database can go, in minutes (1440 = 24 h)
ALTER SYSTEM SET db_flashback_retention_target = 1440 SCOPE=BOTH;

-- 4. Enable Flashback Database (possible while the database is open in 19c)
ALTER DATABASE FLASHBACK ON;

-- 5. Verification: expect ARCHIVELOG and YES
SELECT name, log_mode, flashback_on FROM v$database;

-- 6. Verification: FRA location and size
SHOW PARAMETER db_recovery_file_dest
SHOW PARAMETER db_flashback_retention_target

-- 7. Verification: flashback logs are being created
SELECT oldest_flashback_time, retention_target, flashback_size
FROM v$flashback_database_log;

SPOOL OFF
