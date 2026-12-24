-- ============================================================
-- T5_07_avant_restauration.sql
-- Archive the current redo and close the PDB (RMAN needs it closed)
-- Run as SYSDBA at the CDB root: sqlplus / as sysdba
-- ============================================================
SET LINESIZE 200 PAGESIZE 100
COL name FORMAT A12
COL open_mode FORMAT A12

SPOOL logs\T5_07_avant_restauration.log

-- 1. Make sure all redo up to the target SCN is archived
ALTER SYSTEM ARCHIVE LOG CURRENT;

-- 2. Close the pluggable database (all its sessions are disconnected)
ALTER PLUGGABLE DATABASE orclpdb CLOSE IMMEDIATE;

-- 3. Check: ORCLPDB must be MOUNTED
SELECT name, open_mode FROM v$pdbs;

SPOOL OFF
