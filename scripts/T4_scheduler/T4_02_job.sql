-- ============================================================
-- T4_02_job.sql
-- DBMS_SCHEDULER job: rolling guaranteed restore point every 2 minutes
-- Run as SYSDBA: sqlplus / as sysdba (the script reconnects as shield_admin)
-- ============================================================
SET LINESIZE 200 PAGESIZE 100
COL job_name FORMAT A20
COL repeat_interval FORMAT A28
COL name FORMAT A24
COL time FORMAT A32

SPOOL logs\T4_02_job.log

CONNECT shield_admin/"Admin#2026"@localhost:1521/orclpdb
SHOW USER

-- 1. Create the job (enabled, starts now, repeats every 2 minutes)
BEGIN
  DBMS_SCHEDULER.CREATE_JOB(
    job_name        => 'JOB_RP_GLISSANT',
    job_type        => 'PLSQL_BLOCK',
    job_action      => 'BEGIN sys.prc_rp_glissant(3); END;',
    start_date      => SYSTIMESTAMP,
    repeat_interval => 'FREQ=MINUTELY;INTERVAL=2',
    enabled         => TRUE,
    comments        => 'RansomShield: rolling guaranteed restore point, keeps the last 3');
END;
/

-- 2. Run it once right now, in this session, so there is a restore point immediately
EXEC DBMS_SCHEDULER.RUN_JOB('JOB_RP_GLISSANT', TRUE);

-- 3. State of the job
SELECT job_name, enabled, state, repeat_interval, run_count, failure_count
FROM user_scheduler_jobs;

-- 4. Restore points now available
SELECT name, scn, TO_CHAR(time, 'YYYY-MM-DD HH24:MI:SS') AS time,
       guarantee_flashback_database AS garanti
FROM v$restore_point ORDER BY scn;

SPOOL OFF

-- Go back to SYSDBA
CONNECT / AS SYSDBA
