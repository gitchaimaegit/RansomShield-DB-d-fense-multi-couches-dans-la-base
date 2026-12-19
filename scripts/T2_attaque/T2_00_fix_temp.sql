-- ============================================================
-- T2_00_fix_temp.sql
-- Give ORCLPDB a working temporary tablespace (ORA-25153 fix)
-- Run as SYSDBA: sqlplus / as sysdba
-- ============================================================
SET LINESIZE 200 PAGESIZE 100
SET SERVEROUTPUT ON
COL property_value FORMAT A30
COL tablespace_name FORMAT A20
COL file_name FORMAT A70
COL username FORMAT A15
COL temporary_tablespace FORMAT A20

SPOOL logs\T2_00_fix_temp.log

ALTER SESSION SET CONTAINER = ORCLPDB;
SHOW CON_NAME

-- 1. State BEFORE: default temp tablespace, its tempfiles, users' temp tablespace
SELECT property_value FROM database_properties
WHERE property_name = 'DEFAULT_TEMP_TABLESPACE';

SELECT tablespace_name, file_name FROM dba_temp_files;

SELECT username, temporary_tablespace FROM dba_users
WHERE username IN ('SHIELD_OWNER','APP_COMPTA','SHIELD_ADMIN');

-- 2. Create a temporary tablespace next to the PDB's SYSTEM datafile
DECLARE
  v_dir VARCHAR2(500);
BEGIN
  SELECT SUBSTR(name, 1, INSTR(name, '\', -1))
    INTO v_dir
    FROM v$datafile
   WHERE UPPER(name) LIKE '%SYSTEM%' AND ROWNUM = 1;

  EXECUTE IMMEDIATE
    'CREATE TEMPORARY TABLESPACE ts_shield_temp TEMPFILE ''' || v_dir ||
    'ts_shield_temp01.dbf'' SIZE 200M AUTOEXTEND ON NEXT 50M MAXSIZE 1G';
  DBMS_OUTPUT.PUT_LINE('Temporary tablespace created in ' || v_dir);
END;
/

-- 3. Make it the default temporary tablespace of the PDB
ALTER DATABASE DEFAULT TEMPORARY TABLESPACE ts_shield_temp;

-- 4. Assign it to the three project accounts
ALTER USER shield_owner TEMPORARY TABLESPACE ts_shield_temp;
ALTER USER app_compta   TEMPORARY TABLESPACE ts_shield_temp;
ALTER USER shield_admin TEMPORARY TABLESPACE ts_shield_temp;

-- 5. State AFTER
SELECT property_value FROM database_properties
WHERE property_name = 'DEFAULT_TEMP_TABLESPACE';

SELECT tablespace_name, file_name FROM dba_temp_files;

SELECT username, temporary_tablespace FROM dba_users
WHERE username IN ('SHIELD_OWNER','APP_COMPTA','SHIELD_ADMIN');

SPOOL OFF
