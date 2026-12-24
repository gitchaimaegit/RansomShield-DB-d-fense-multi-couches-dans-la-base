-- ============================================================
-- T3_05_fix_sql_capture.sql
-- Replace journaliser_dml: capture the real DML statement from V$SQL
-- (V$SESSION.SQL_ID pointed to the procedure's own query)
-- Run as SYSDBA: sqlplus / as sysdba
-- ============================================================
SET LINESIZE 200 PAGESIZE 100
SPOOL logs\T3_05_fix_sql_capture.log

ALTER SESSION SET CONTAINER = ORCLPDB;
CONNECT shield_admin/"Admin#2026"@localhost:1521/orclpdb
SHOW USER

CREATE OR REPLACE PROCEDURE journaliser_dml (
  p_table     IN VARCHAR2,
  p_operation IN VARCHAR2,
  p_nb_lignes IN NUMBER
) AUTHID DEFINER AS
  PRAGMA AUTONOMOUS_TRANSACTION;
  v_sid     NUMBER := TO_NUMBER(SYS_CONTEXT('USERENV', 'SID'));
  v_serial  NUMBER;
  v_user    VARCHAR2(30);
  v_machine VARCHAR2(64);
  v_prog    VARCHAR2(64);
  v_sql_id  VARCHAR2(13);
  v_sql_txt VARCHAR2(200);
  v_seuil   NUMBER;
  v_fenetre NUMBER;
  v_total   NUMBER;
  v_deja    NUMBER;
  v_ligne   VARCHAR2(600);
  v_f       UTL_FILE.FILE_TYPE;
  v_err     VARCHAR2(500);
BEGIN
  -- Who is running the statement? (dynamic view V$SESSION)
  SELECT serial#, username, machine, program
    INTO v_serial, v_user, v_machine, v_prog
    FROM v$session
   WHERE sid = v_sid;

  -- Log the event (the statement text is looked up only when an alert is raised)
  INSERT INTO evenements_dml
    (sid, serial_no, utilisateur, machine, programme, operation, table_cible, nb_lignes)
  VALUES
    (v_sid, v_serial, v_user, v_machine, v_prog, p_operation, p_table, p_nb_lignes);

  -- Read the thresholds
  SELECT valeur INTO v_seuil   FROM seuils WHERE nom = 'LIGNES_PAR_MINUTE';
  SELECT valeur INTO v_fenetre FROM seuils WHERE nom = 'FENETRE_SEC';

  -- Rows modified by this session inside the sliding window
  SELECT NVL(SUM(nb_lignes), 0) INTO v_total
    FROM evenements_dml
   WHERE sid = v_sid AND serial_no = v_serial
     AND date_evt > SYSTIMESTAMP - NUMTODSINTERVAL(v_fenetre, 'SECOND');

  IF v_total > v_seuil THEN
    -- One alert per session and per window, not one per statement
    SELECT COUNT(*) INTO v_deja FROM alertes
     WHERE sid = v_sid AND serial_no = v_serial
       AND date_alerte > SYSTIMESTAMP - NUMTODSINTERVAL(v_fenetre, 'SECOND');

    IF v_deja = 0 THEN
      -- The statement behind the alert: latest matching DML of this user in V$SQL
      -- (command_type 6 = UPDATE, 7 = DELETE)
      BEGIN
        SELECT sql_id, SUBSTR(sql_text, 1, 200)
          INTO v_sql_id, v_sql_txt
          FROM (SELECT sql_id, sql_text
                  FROM v$sql
                 WHERE parsing_schema_name = v_user
                   AND command_type = DECODE(p_operation, 'UPDATE', 6, 'DELETE', 7)
                   AND UPPER(sql_text) LIKE p_operation || '%' || p_table || '%'
                 ORDER BY last_active_time DESC)
         WHERE ROWNUM = 1;
      EXCEPTION WHEN NO_DATA_FOUND THEN
        v_sql_id := NULL;
        v_sql_txt := NULL;
      END;

      INSERT INTO alertes
        (sid, serial_no, utilisateur, machine, programme, lignes_fenetre, seuil, sql_id, texte_sql)
      VALUES
        (v_sid, v_serial, v_user, v_machine, v_prog, v_total, v_seuil, v_sql_id, v_sql_txt);

      -- Same alert written to a log file
      v_ligne := TO_CHAR(SYSTIMESTAMP, 'YYYY-MM-DD HH24:MI:SS')
        || ' ALERT sid=' || v_sid || ' serial=' || v_serial
        || ' user=' || v_user || ' machine=' || v_machine
        || ' rows_in_window=' || v_total || ' threshold=' || v_seuil
        || ' sql_id=' || v_sql_id;
      BEGIN
        v_f := UTL_FILE.FOPEN('DIR_ALERTES', 'alertes_ransomshield.log', 'a');
        UTL_FILE.PUT_LINE(v_f, v_ligne);
        UTL_FILE.FCLOSE(v_f);
      EXCEPTION WHEN OTHERS THEN
        v_err := 'File write failed: ' || SUBSTR(SQLERRM, 1, 400);
        INSERT INTO erreurs_monitor (message) VALUES (v_err);
      END;
    END IF;
  END IF;

  COMMIT;
EXCEPTION WHEN OTHERS THEN
  v_err := SUBSTR(SQLERRM, 1, 500);
  ROLLBACK;
  INSERT INTO erreurs_monitor (message) VALUES (v_err);
  COMMIT;
END journaliser_dml;
/
SHOW ERRORS

SELECT object_name, status FROM user_objects WHERE object_name = 'JOURNALISER_DML';

SPOOL OFF

-- Go back to SYSDBA so the next script starts from the CDB root
CONNECT / AS SYSDBA
