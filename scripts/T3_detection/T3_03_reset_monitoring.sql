-- ============================================================
-- T3_03_reset_monitoring.sql
-- Empty the monitoring tables before a detection test
-- Run as SYSDBA: sqlplus / as sysdba
-- ============================================================
SET LINESIZE 200 PAGESIZE 100
SPOOL logs\T3_03_reset_monitoring.log

CONNECT shield_admin/"Admin#2026"@localhost:1521/orclpdb
SHOW USER

DELETE FROM evenements_dml;
DELETE FROM alertes;
DELETE FROM erreurs_monitor;
COMMIT;

SELECT (SELECT COUNT(*) FROM evenements_dml) AS evenements,
       (SELECT COUNT(*) FROM alertes)        AS alertes,
       (SELECT COUNT(*) FROM erreurs_monitor) AS erreurs
FROM dual;

SPOOL OFF

-- Go back to SYSDBA so the next script starts from the CDB root
CONNECT / AS SYSDBA
