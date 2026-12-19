-- ============================================================
-- T1_03_users.sql
-- Create the tablespace and the three accounts inside ORCLPDB
-- Run as SYSDBA: sqlplus / as sysdba
-- ============================================================
SET LINESIZE 200 PAGESIZE 100
SET SERVEROUTPUT ON
COL username FORMAT A15
COL privilege FORMAT A25
COL granted_role FORMAT A25

SPOOL logs\T1_03_users.log

-- 1. Work inside the pluggable database, not the CDB root
ALTER SESSION SET CONTAINER = ORCLPDB;
SHOW CON_NAME

-- 2. Dedicated tablespace, created next to the PDB's SYSTEM datafile
DECLARE
  v_dir VARCHAR2(500);
BEGIN
  SELECT SUBSTR(name, 1, INSTR(name, '\', -1))
    INTO v_dir
    FROM v$datafile
   WHERE UPPER(name) LIKE '%SYSTEM%' AND ROWNUM = 1;

  EXECUTE IMMEDIATE
    'CREATE TABLESPACE ts_shield DATAFILE ''' || v_dir || 'ts_shield01.dbf'' ' ||
    'SIZE 200M AUTOEXTEND ON NEXT 50M MAXSIZE 2G';
  DBMS_OUTPUT.PUT_LINE('Tablespace created in ' || v_dir);
END;
/

-- 3. Schema owner: owns the tables (documents, invoices, clients)
CREATE USER shield_owner IDENTIFIED BY "Owner#2026"
  DEFAULT TABLESPACE ts_shield QUOTA UNLIMITED ON ts_shield;
GRANT CREATE SESSION, CREATE TABLE, CREATE TRIGGER, CREATE PROCEDURE TO shield_owner;

-- 4. Application account, DELIBERATELY over-privileged (ransomware entry point)
CREATE USER app_compta IDENTIFIED BY "App#2026"
  DEFAULT TABLESPACE ts_shield QUOTA UNLIMITED ON ts_shield;
GRANT CREATE SESSION TO app_compta;
GRANT SELECT ANY TABLE, INSERT ANY TABLE, UPDATE ANY TABLE, DELETE ANY TABLE TO app_compta;
-- used by the simulated encryption (T2)
GRANT EXECUTE ON SYS.DBMS_CRYPTO TO app_compta;
GRANT EXECUTE ON SYS.DBMS_LOB    TO app_compta;

-- 5. Defender account: monitoring and reaction (T3 to T5)
CREATE USER shield_admin IDENTIFIED BY "Admin#2026"
  DEFAULT TABLESPACE ts_shield QUOTA UNLIMITED ON ts_shield;
GRANT CREATE SESSION, CREATE TABLE, CREATE PROCEDURE, CREATE TRIGGER,
      CREATE JOB,
      ALTER USER, ALTER SYSTEM, FLASHBACK ANY TABLE, SELECT ANY DICTIONARY
  TO shield_admin;
GRANT SELECT ON sys.v_$session      TO shield_admin;
GRANT SELECT ON sys.v_$sql          TO shield_admin;
GRANT SELECT ON sys.v_$sqlarea      TO shield_admin;
GRANT SELECT ON sys.v_$log          TO shield_admin;
GRANT SELECT ON sys.v_$archived_log TO shield_admin;
GRANT EXECUTE ON SYS.DBMS_FLASHBACK TO shield_admin;

-- 6. Verification: the three accounts exist and are OPEN
SELECT username, account_status, default_tablespace
FROM dba_users
WHERE username IN ('SHIELD_OWNER','APP_COMPTA','SHIELD_ADMIN');

-- 7. Verification: system privileges of the application account
SELECT grantee, privilege
FROM dba_sys_privs
WHERE grantee = 'APP_COMPTA'
ORDER BY privilege;

SPOOL OFF
