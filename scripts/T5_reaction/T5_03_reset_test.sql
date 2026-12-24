-- ============================================================
-- T5_03_reset_test.sql
-- Put everything back before a test: unlock, restart the job, restore readable data,
-- empty the monitoring tables
-- Run as SYSDBA: sqlplus / as sysdba
-- ============================================================
SET LINESIZE 200 PAGESIZE 100
SET SERVEROUTPUT ON
COL username FORMAT A15
COL account_status FORMAT A15
COL job_name FORMAT A20

SPOOL logs\T5_03_reset_test.log

-- 1. Unlock the application account and restart the rolling restore points
CONNECT shield_admin/"Admin#2026"@localhost:1521/orclpdb
SHOW USER
ALTER USER app_compta ACCOUNT UNLOCK;
EXEC DBMS_SCHEDULER.ENABLE('JOB_RP_GLISSANT');

-- 2. Readable content back (testing convenience; the real restore is RMAN, next step)
CONNECT shield_owner/"Owner#2026"@localhost:1521/orclpdb
SHOW USER
UPDATE documents
   SET contenu = UTL_RAW.CAST_TO_RAW(RPAD('FACTURE ' || id_doc || ' - contenu lisible ', 2000, 'texte '));
COMMIT;

-- 3. Wait for the (ignored) reaction job of the owner, then empty the monitoring tables
CONNECT shield_admin/"Admin#2026"@localhost:1521/orclpdb
SHOW USER
EXEC DBMS_SESSION.SLEEP(8);
DELETE FROM evenements_dml;
DELETE FROM alertes;
DELETE FROM erreurs_monitor;
DELETE FROM incidents;
COMMIT;

-- 4. State check
SELECT username, account_status FROM dba_users WHERE username = 'APP_COMPTA';
SELECT job_name, enabled, state FROM user_scheduler_jobs;
SELECT COUNT(*) AS docs_illisibles FROM shield_owner.documents
WHERE DBMS_LOB.INSTR(contenu, UTL_RAW.CAST_TO_RAW('FACTURE'), 1, 1) = 0;

SPOOL OFF

-- Go back to SYSDBA
CONNECT / AS SYSDBA
