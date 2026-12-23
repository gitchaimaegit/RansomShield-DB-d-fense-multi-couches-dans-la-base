-- ============================================================
-- T1_03b_fix_grants.sql
-- Fix the two grants that failed in T1_03_users.sql
-- Run as SYSDBA: sqlplus / as sysdba
-- ============================================================
SET LINESIZE 200 PAGESIZE 100
COL grantee FORMAT A15
COL privilege FORMAT A25
COL table_name FORMAT A15

SPOOL logs\T1_03b_fix_grants.log

ALTER SESSION SET CONTAINER = ORCLPDB;
SHOW CON_NAME

-- 1. DBMS_CRYPTO for the application account (simulated encryption in T2)
GRANT EXECUTE ON SYS.DBMS_CRYPTO TO app_compta;

-- 2. System privileges of the defender account (without restore point privileges)
GRANT CREATE SESSION, CREATE TABLE, CREATE PROCEDURE, CREATE TRIGGER,
      CREATE JOB,
      ALTER USER, ALTER SYSTEM, FLASHBACK ANY TABLE, SELECT ANY DICTIONARY
  TO shield_admin;

-- 3. Verification: system privileges of shield_admin (expect 9)
SELECT grantee, privilege FROM dba_sys_privs
WHERE grantee = 'SHIELD_ADMIN' ORDER BY privilege;

-- 4. Verification: object privileges of app_compta (expect DBMS_CRYPTO and DBMS_LOB)
SELECT grantee, table_name, privilege FROM dba_tab_privs
WHERE grantee = 'APP_COMPTA' ORDER BY table_name;

SPOOL OFF
