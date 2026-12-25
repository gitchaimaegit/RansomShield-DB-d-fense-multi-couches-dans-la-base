-- ============================================================
-- T4_03_verification.sql
-- Check the job history and the rolling restore points (run a few minutes later)
-- Run as SYSDBA: sqlplus / as sysdba
-- ============================================================
SET LINESIZE 200 PAGESIZE 100
COL job_name FORMAT A20
COL status FORMAT A12
COL name FORMAT A24
COL debut FORMAT A10
COL additional_info FORMAT A60

SPOOL logs\T4_03_verification.log

CONNECT shield_admin/"Admin#2026"@localhost:1521/orclpdb
SHOW USER

-- 1. Job executions so far (expect SUCCEEDED each time)
SELECT job_name, status, TO_CHAR(log_date, 'HH24:MI:SS') AS debut, additional_info
FROM user_scheduler_job_run_details
ORDER BY log_date;

-- 2. Restore points: never more than 3, always the latest ones
SELECT name, scn, TO_CHAR(time, 'HH24:MI:SS') AS heure
FROM v$restore_point ORDER BY scn;

-- 3. Next scheduled run
SELECT job_name, state, TO_CHAR(next_run_date, 'HH24:MI:SS') AS prochain
FROM user_scheduler_jobs;

SPOOL OFF

-- Go back to SYSDBA
CONNECT / AS SYSDBA
