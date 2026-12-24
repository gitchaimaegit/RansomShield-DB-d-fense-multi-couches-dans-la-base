-- ============================================================
-- T5_02_reaction.sql
-- Reaction procedure + detection procedure that launches it
-- Run as SYSDBA: sqlplus / as sysdba (the script reconnects as shield_admin)
-- ============================================================
SET LINESIZE 200 PAGESIZE 100
COL object_name FORMAT A30

SPOOL logs\T5_02_reaction.log

CONNECT shield_admin/"Admin#2026"@localhost:1521/orclpdb
SHOW USER

-- 1. Automatic reaction, executed by a one-time scheduler job (another session)
CREATE OR REPLACE PROCEDURE reagir_attaque (p_sid IN NUMBER, p_serial IN NUMBER)
AUTHID DEFINER AS
  v_user     VARCHAR2(30);
  v_premier  TIMESTAMP;
  v_lignes   NUMBER;
  v_scn_reac NUMBER;
  v_rp       VARCHAR2(30);
  v_scn_rp   NUMBER;
  v_chiffres NUMBER;
  v_verrou   VARCHAR2(3) := 'NON';
  v_tue      VARCHAR2(3) := 'NON';

  -- Append a line to the incident file on disk (survives a database restore)
  PROCEDURE ecrire (p_txt IN VARCHAR2) IS
    v_fic UTL_FILE.FILE_TYPE;
  BEGIN
    v_fic := UTL_FILE.FOPEN('DIR_ALERTES', 'incidents_ransomshield.log', 'a');
    UTL_FILE.PUT_LINE(v_fic, TO_CHAR(SYSTIMESTAMP, 'YYYY-MM-DD HH24:MI:SS') || ' ' || p_txt);
    UTL_FILE.FCLOSE(v_fic);
  EXCEPTION WHEN OTHERS THEN NULL;
  END ecrire;
BEGIN
  SELECT utilisateur INTO v_user
    FROM alertes WHERE sid = p_sid AND serial_no = p_serial AND ROWNUM = 1;

  -- Trusted accounts are never locked or killed (lab simplification)
  IF v_user IN ('SHIELD_OWNER', 'SHIELD_ADMIN', 'SYS', 'SYSTEM') THEN
    ecrire('REACTION SKIPPED trusted account user=' || v_user || ' sid=' || p_sid);
    RETURN;
  END IF;

  -- SCN at the moment of the reaction
  v_scn_reac := DBMS_FLASHBACK.GET_SYSTEM_CHANGE_NUMBER;

  -- 1. Freeze the rolling restore points: the clean one must not be dropped
  BEGIN
    DBMS_SCHEDULER.DISABLE('JOB_RP_GLISSANT', TRUE);
  EXCEPTION WHEN OTHERS THEN
    ecrire('FREEZE FAILED ' || SUBSTR(SQLERRM, 1, 200));
  END;

  -- 2. Lock the account first, so the attacker cannot reconnect
  BEGIN
    EXECUTE IMMEDIATE 'ALTER USER ' || DBMS_ASSERT.SIMPLE_SQL_NAME(v_user) || ' ACCOUNT LOCK';
    v_verrou := 'OUI';
  EXCEPTION WHEN OTHERS THEN
    ecrire('LOCK FAILED ' || SUBSTR(SQLERRM, 1, 200));
  END;

  -- 3. Kill the attacker's session
  BEGIN
    EXECUTE IMMEDIATE 'ALTER SYSTEM KILL SESSION ''' || p_sid || ',' || p_serial || ''' IMMEDIATE';
    v_tue := 'OUI';
  EXCEPTION WHEN OTHERS THEN
    -- ORA-00031 = session already marked for kill: the kill is effective
    IF SQLCODE = -31 THEN
      v_tue := 'OUI';
    ELSE
      ecrire('KILL FAILED ' || SUBSTR(SQLERRM, 1, 200));
    END IF;
  END;

  -- 4. First modification of this session and rows seen so far
  SELECT MIN(date_evt), NVL(SUM(nb_lignes), 0)
    INTO v_premier, v_lignes
    FROM evenements_dml
   WHERE sid = p_sid AND serial_no = p_serial;

  -- 5. Last clean restore point: the newest one taken BEFORE the first modification
  BEGIN
    SELECT name, scn INTO v_rp, v_scn_rp
      FROM (SELECT name, scn
              FROM v$restore_point
             WHERE name LIKE 'RP\_GLISS\_%' ESCAPE '\'
               AND time < v_premier
             ORDER BY scn DESC)
     WHERE ROWNUM = 1;
  EXCEPTION WHEN NO_DATA_FOUND THEN
    v_rp := NULL;
    v_scn_rp := NULL;
  END;

  -- 6. Damage: documents that are no longer readable (wait 1 s so the kill is done)
  DBMS_SESSION.SLEEP(1);
  SELECT COUNT(*) INTO v_chiffres
    FROM shield_owner.documents
   WHERE DBMS_LOB.INSTR(contenu, UTL_RAW.CAST_TO_RAW('FACTURE'), 1, 1) = 0;

  -- 7. Incident record: table and file
  INSERT INTO incidents
    (sid, serial_no, utilisateur, premier_dml, lignes_vues, docs_chiffres,
     scn_reaction, point_restauration, scn_point, compte_verrouille, session_tuee)
  VALUES
    (p_sid, p_serial, v_user, v_premier, v_lignes, v_chiffres,
     v_scn_reac, v_rp, v_scn_rp, v_verrou, v_tue);
  COMMIT;

  ecrire('REACTION user=' || v_user || ' sid=' || p_sid || ' serial=' || p_serial
      || ' locked=' || v_verrou || ' killed=' || v_tue
      || ' docs_encrypted=' || v_chiffres
      || ' scn_reaction=' || v_scn_reac
      || ' clean_restore_point=' || NVL(v_rp, 'NONE') || ' scn_point=' || NVL(TO_CHAR(v_scn_rp), 'NONE'));
EXCEPTION WHEN OTHERS THEN
  ecrire('REACTION ERROR ' || SUBSTR(SQLERRM, 1, 300));
END reagir_attaque;
/
SHOW ERRORS

-- 2. Detection procedure (T3_05 version) + automatic launch of the reaction
CREATE OR REPLACE PROCEDURE journaliser_dml (
  p_table     IN VARCHAR2,
  p_operation IN VARCHAR2,
  p_nb_lignes IN NUMBER
) AUTHID DEFINER AS
  PRAGMA AUTONOMOUS_TRANSACTION;
  v_sid      NUMBER := TO_NUMBER(SYS_CONTEXT('USERENV', 'SID'));
  v_serial   NUMBER;
  v_user     VARCHAR2(30);
  v_machine  VARCHAR2(64);
  v_prog     VARCHAR2(64);
  v_sql_id   VARCHAR2(13);
  v_sql_txt  VARCHAR2(200);
  v_seuil    NUMBER;
  v_fenetre  NUMBER;
  v_reaction NUMBER;
  v_total    NUMBER;
  v_deja     NUMBER;
  v_ligne    VARCHAR2(600);
  v_f        UTL_FILE.FILE_TYPE;
  v_err      VARCHAR2(500);
BEGIN
  SELECT serial#, username, machine, program
    INTO v_serial, v_user, v_machine, v_prog
    FROM v$session
   WHERE sid = v_sid;

  INSERT INTO evenements_dml
    (sid, serial_no, utilisateur, machine, programme, operation, table_cible, nb_lignes)
  VALUES
    (v_sid, v_serial, v_user, v_machine, v_prog, p_operation, p_table, p_nb_lignes);

  SELECT valeur INTO v_seuil   FROM seuils WHERE nom = 'LIGNES_PAR_MINUTE';
  SELECT valeur INTO v_fenetre FROM seuils WHERE nom = 'FENETRE_SEC';
  SELECT NVL(MAX(valeur), 0) INTO v_reaction FROM seuils WHERE nom = 'REACTION_AUTO';

  SELECT NVL(SUM(nb_lignes), 0) INTO v_total
    FROM evenements_dml
   WHERE sid = v_sid AND serial_no = v_serial
     AND date_evt > SYSTIMESTAMP - NUMTODSINTERVAL(v_fenetre, 'SECOND');

  IF v_total > v_seuil THEN
    SELECT COUNT(*) INTO v_deja FROM alertes
     WHERE sid = v_sid AND serial_no = v_serial
       AND date_alerte > SYSTIMESTAMP - NUMTODSINTERVAL(v_fenetre, 'SECOND');

    IF v_deja = 0 THEN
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

      -- Automatic reaction: a session cannot kill itself, so a one-time job does it
      IF v_reaction = 1 THEN
        BEGIN
          DBMS_SCHEDULER.CREATE_JOB(
            job_name   => 'REACT_' || v_sid || '_' || v_serial,
            job_type   => 'PLSQL_BLOCK',
            job_action => 'BEGIN reagir_attaque(' || v_sid || ',' || v_serial || '); END;',
            start_date => SYSTIMESTAMP,
            enabled    => TRUE,
            auto_drop  => TRUE);
        EXCEPTION WHEN OTHERS THEN
          v_err := 'Reaction job failed: ' || SUBSTR(SQLERRM, 1, 400);
          INSERT INTO erreurs_monitor (message) VALUES (v_err);
        END;
      END IF;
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

-- 3. Verification: both procedures VALID
SELECT object_name, status FROM user_objects
WHERE object_name IN ('REAGIR_ATTAQUE', 'JOURNALISER_DML');

SPOOL OFF

-- Go back to SYSDBA
CONNECT / AS SYSDBA
