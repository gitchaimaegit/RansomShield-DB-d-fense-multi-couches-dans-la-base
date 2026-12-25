-- ============================================================
-- T3_00_cleanup.sql
-- Remove all T3 objects of shield_admin so T3_01 can be re-run from scratch
-- Run as SYSDBA: sqlplus / as sysdba
-- ============================================================
SET LINESIZE 200 PAGESIZE 100
COL object_name FORMAT A30
COL object_type FORMAT A15

SPOOL logs\T3_00_cleanup.log

CONNECT shield_admin/"Admin#2026"@localhost:1521/orclpdb
SHOW USER

-- An error "table does not exist" here is harmless (nothing to remove)
DROP PROCEDURE journaliser_dml;
DROP TABLE alertes PURGE;
DROP TABLE evenements_dml PURGE;
DROP TABLE erreurs_monitor PURGE;
DROP TABLE seuils PURGE;

-- Verification: the schema should now be empty
SELECT object_name, object_type FROM user_objects;

SPOOL OFF

-- Go back to SYSDBA so the next script starts from the CDB root
CONNECT / AS SYSDBA
