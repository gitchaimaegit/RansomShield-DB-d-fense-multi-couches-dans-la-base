-- ============================================================
-- T4_01_procedure_rp.sql
-- SYS procedure that creates a guaranteed restore point on ORCLPDB
-- and keeps only the most recent ones
-- Run as SYSDBA: sqlplus / as sysdba
-- ============================================================
SET LINESIZE 200 PAGESIZE 100
COL object_name FORMAT A30
COL name FORMAT A30

SPOOL logs\T4_01_procedure_rp.log

ALTER SESSION SET CONTAINER = ORCLPDB;
SHOW CON_NAME

-- 1. Procedure owned by SYS (definer rights): only SYS may create guaranteed restore points
CREATE OR REPLACE PROCEDURE sys.prc_rp_glissant (p_garder IN NUMBER DEFAULT 3)
AUTHID DEFINER AS
  -- name like RP_GLISS_261223_214500 (max 30 characters)
  v_nom VARCHAR2(30) := 'RP_GLISS_' || TO_CHAR(SYSDATE, 'YYMMDD_HH24MISS');
BEGIN
  -- New guaranteed restore point: flashback logs are kept back to this moment
  EXECUTE IMMEDIATE 'CREATE RESTORE POINT ' || v_nom || ' GUARANTEE FLASHBACK DATABASE';

  -- Drop the oldest ones, keep only the last p_garder (frees space in the FRA)
  FOR r IN (SELECT name
              FROM (SELECT name, ROW_NUMBER() OVER (ORDER BY scn DESC) AS rn
                      FROM v$restore_point
                     WHERE name LIKE 'RP\_GLISS\_%' ESCAPE '\')
             WHERE rn > p_garder) LOOP
    EXECUTE IMMEDIATE 'DROP RESTORE POINT ' || r.name;
  END LOOP;
END prc_rp_glissant;
/
SHOW ERRORS

-- 2. The defender account may run it and read the restore points, nothing more
GRANT EXECUTE ON sys.prc_rp_glissant TO shield_admin;
GRANT SELECT  ON sys.v_$restore_point TO shield_admin;

-- 3. Verification
SELECT object_name, status FROM dba_objects
WHERE owner = 'SYS' AND object_name = 'PRC_RP_GLISSANT';

-- 4. The scheduler needs job queue processes (must be > 0)
SHOW PARAMETER job_queue_processes

SPOOL OFF

-- Go back to SYSDBA so the next script starts from the CDB root
CONNECT / AS SYSDBA
