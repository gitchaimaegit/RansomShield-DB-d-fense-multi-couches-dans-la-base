-- ============================================================
-- T3_02_triggers.sql
-- Triggers on DOCUMENTS and FACTURES: count modified rows per statement
-- Run as SYSDBA: sqlplus / as sysdba (the script reconnects as shield_owner)
-- ============================================================
SET LINESIZE 200 PAGESIZE 100
COL trigger_name FORMAT A30
COL table_name FORMAT A15
COL triggering_event FORMAT A20

SPOOL logs\T3_02_triggers.log

CONNECT shield_owner/"Owner#2026"@localhost:1521/orclpdb
SHOW USER

-- Compound trigger: count rows in AFTER EACH ROW, report once in AFTER STATEMENT
CREATE OR REPLACE TRIGGER trg_surv_documents
FOR UPDATE OR DELETE ON documents
COMPOUND TRIGGER
  v_nb NUMBER := 0;
  v_op VARCHAR2(10);
AFTER EACH ROW IS
BEGIN
  v_nb := v_nb + 1;
  v_op := CASE WHEN UPDATING THEN 'UPDATE' ELSE 'DELETE' END;
END AFTER EACH ROW;
AFTER STATEMENT IS
BEGIN
  IF v_nb > 0 THEN
    shield_admin.journaliser_dml('DOCUMENTS', v_op, v_nb);
  END IF;
  v_nb := 0;
END AFTER STATEMENT;
END trg_surv_documents;
/
SHOW ERRORS

CREATE OR REPLACE TRIGGER trg_surv_factures
FOR UPDATE OR DELETE ON factures
COMPOUND TRIGGER
  v_nb NUMBER := 0;
  v_op VARCHAR2(10);
AFTER EACH ROW IS
BEGIN
  v_nb := v_nb + 1;
  v_op := CASE WHEN UPDATING THEN 'UPDATE' ELSE 'DELETE' END;
END AFTER EACH ROW;
AFTER STATEMENT IS
BEGIN
  IF v_nb > 0 THEN
    shield_admin.journaliser_dml('FACTURES', v_op, v_nb);
  END IF;
  v_nb := 0;
END AFTER STATEMENT;
END trg_surv_factures;
/
SHOW ERRORS

-- Verification: both triggers must be ENABLED
SELECT trigger_name, table_name, triggering_event, status FROM user_triggers;

SPOOL OFF

-- Go back to SYSDBA so the next script starts from the CDB root
CONNECT / AS SYSDBA
