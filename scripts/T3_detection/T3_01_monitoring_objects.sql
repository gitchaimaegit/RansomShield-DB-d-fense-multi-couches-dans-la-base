-- ============================================================
-- T3_01_monitoring_objects.sql
-- Monitoring tables, threshold table and logging procedure
-- Run as SYSDBA: sqlplus / as sysdba (the script reconnects as shield_admin)
-- ============================================================
SET LINESIZE 200 PAGESIZE 100
COL object_name FORMAT A30
COL object_type FORMAT A15
COL nom FORMAT A20
COL description FORMAT A60

SPOOL logs\T3_01_monitoring_objects.log

ALTER SESSION SET CONTAINER = ORCLPDB;
SHOW CON_NAME

-- 1. Directory object so the alert file can be written by UTL_FILE
CREATE OR REPLACE DIRECTORY dir_alertes AS 'C:\app\chaimae\ransomshield_alerts';
GRANT READ, WRITE ON DIRECTORY dir_alertes TO shield_admin;
-- Identity columns create a hidden sequence, so the account needs this privilege
GRANT CREATE SEQUENCE TO shield_admin;

-- 2. Continue as the defender account
CONNECT shield_admin/"Admin#2026"@localhost:1521/orclpdb
SHOW USER

-- 3. Thresholds (editable without touching the code)
CREATE TABLE seuils (
  nom         VARCHAR2(30) PRIMARY KEY,
  valeur      NUMBER       NOT NULL,
  description VARCHAR2(200)
);
INSERT INTO seuils VALUES ('LIGNES_PAR_MINUTE', 500, 'Rows modified by one session inside the window');
INSERT INTO seuils VALUES ('FENETRE_SEC', 60, 'Length of the sliding window in seconds');
COMMIT;

-- 4. One row per UPDATE/DELETE statement seen by the triggers
CREATE TABLE evenements_dml (
  id_evt      NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  date_evt    TIMESTAMP DEFAULT SYSTIMESTAMP NOT NULL,
  sid         NUMBER,
  serial_no   NUMBER,
  utilisateur VARCHAR2(30),
  machine     VARCHAR2(64),
  programme   VARCHAR2(64),
  operation   VARCHAR2(10),
  table_cible VARCHAR2(30),
  nb_lignes   NUMBER,
  sql_id      VARCHAR2(13)
);
CREATE INDEX idx_evt_session ON evenements_dml (sid, serial_no, date_evt);

-- 5. Alerts raised when the threshold is exceeded
CREATE TABLE alertes (
  id_alerte      NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  date_alerte    TIMESTAMP DEFAULT SYSTIMESTAMP NOT NULL,
  niveau         VARCHAR2(10) DEFAULT 'ALERTE' NOT NULL,
  sid            NUMBER,
  serial_no      NUMBER,
  utilisateur    VARCHAR2(30),
  machine        VARCHAR2(64),
  programme      VARCHAR2(64),
  lignes_fenetre NUMBER,
  seuil          NUMBER,
  sql_id         VARCHAR2(13),
  texte_sql      VARCHAR2(200)
);

-- 6. Errors of the monitoring code itself (the trigger must never break the application)
CREATE TABLE erreurs_monitor (
  date_err TIMESTAMP DEFAULT SYSTIMESTAMP NOT NULL,
  message  VARCHAR2(500)
);

-- 7. Logging procedure called by the triggers.
--    AUTONOMOUS_TRANSACTION: it commits on its own, independent of the monitored transaction.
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
  SELECT serial#, username, machine, program, sql_id
    INTO v_serial, v_user, v_machine, v_prog, v_sql_id
    FROM v$session
   WHERE sid = v_sid;

  -- Text of the statement (dynamic view V$SQL)
  BEGIN
    SELECT SUBSTR(sql_text, 1, 200) INTO v_sql_txt
      FROM v$sql WHERE sql_id = v_sql_id AND ROWNUM = 1;
  EXCEPTION WHEN NO_DATA_FOUND THEN v_sql_txt := NULL;
  END;

  -- Log the event
  INSERT INTO evenements_dml
    (sid, serial_no, utilisateur, machine, programme, operation, table_cible, nb_lignes, sql_id)
  VALUES
    (v_sid, v_serial, v_user, v_machine, v_prog, p_operation, p_table, p_nb_lignes, v_sql_id);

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

-- 8. Allow the schema owner's triggers to call it
GRANT EXECUTE ON journaliser_dml TO shield_owner;

-- 9. Verification
SELECT object_name, object_type, status FROM user_objects ORDER BY object_type, object_name;
SELECT nom, valeur, description FROM seuils;

SPOOL OFF

-- Go back to SYSDBA so the next script starts from the CDB root
CONNECT / AS SYSDBA
