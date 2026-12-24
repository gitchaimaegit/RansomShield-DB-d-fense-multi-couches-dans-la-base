-- ============================================================
-- T6_03_mesure.sql
-- Record the result of one attack run (table + CSV file on disk)
-- Run right after the attack: @scripts\T6_mesure\T6_03_mesure.sql SANS_DEFENSE
-- (names used: SANS_DEFENSE, SEUIL_SIMPLE, RANSOMSHIELD)
-- ============================================================
SET LINESIZE 200 PAGESIZE 100
SET VERIFY OFF
SET SERVEROUTPUT ON
COL mode_nom FORMAT A14

SPOOL logs\T6_03_mesure_&1..log

CONNECT shield_admin/"Admin#2026"@localhost:1521/orclpdb
SET SERVEROUTPUT ON
SHOW USER

DECLARE
  v_premier TIMESTAMP;
  v_alerte  TIMESTAMP;
  v_reac    TIMESTAMP;
  v_seuil   NUMBER;
  v_ra      NUMBER;
  v_det     NUMBER;
  v_rea     NUMBER;
  v_chif    NUMBER;
  v_sauv    NUMBER;
  v_fic     UTL_FILE.FILE_TYPE;

  -- seconds between two timestamps (NULL if one of them is missing)
  FUNCTION secs (a IN TIMESTAMP, b IN TIMESTAMP) RETURN NUMBER IS
  BEGIN
    IF a IS NULL OR b IS NULL THEN RETURN NULL; END IF;
    RETURN ROUND(EXTRACT(SECOND FROM (b - a)) + 60 * EXTRACT(MINUTE FROM (b - a))
               + 3600 * EXTRACT(HOUR FROM (b - a)), 1);
  END secs;
BEGIN
  SELECT MIN(date_evt)      INTO v_premier FROM evenements_dml WHERE utilisateur = 'APP_COMPTA';
  SELECT MIN(date_alerte)   INTO v_alerte  FROM alertes        WHERE utilisateur = 'APP_COMPTA';
  SELECT MIN(date_reaction) INTO v_reac    FROM incidents      WHERE utilisateur = 'APP_COMPTA';
  SELECT valeur INTO v_seuil FROM seuils WHERE nom = 'LIGNES_PAR_MINUTE';
  SELECT valeur INTO v_ra    FROM seuils WHERE nom = 'REACTION_AUTO';

  v_det := secs(v_premier, v_alerte);
  v_rea := secs(v_premier, v_reac);

  -- damage: documents that are no longer readable
  SELECT SUM(CASE WHEN DBMS_LOB.INSTR(contenu, UTL_RAW.CAST_TO_RAW('FACTURE'), 1, 1) = 0 THEN 1 ELSE 0 END),
         SUM(CASE WHEN DBMS_LOB.INSTR(contenu, UTL_RAW.CAST_TO_RAW('FACTURE'), 1, 1) = 1 THEN 1 ELSE 0 END)
    INTO v_chif, v_sauv
    FROM shield_owner.documents;

  INSERT INTO resultats_modes
    (mode_nom, seuil, reaction_auto, detection_sec, reaction_sec, docs_chiffres, docs_sauves)
  VALUES ('&1', v_seuil, v_ra, v_det, v_rea, v_chif, v_sauv);
  COMMIT;

  -- Same line in a CSV file outside the database (survives a restore of the PDB)
  v_fic := UTL_FILE.FOPEN('DIR_ALERTES', 'comparaison_modes.csv', 'a');
  UTL_FILE.PUT_LINE(v_fic, '&1;' || v_seuil || ';' || v_ra || ';'
    || REPLACE(TO_CHAR(v_det), ',', '.') || ';' || REPLACE(TO_CHAR(v_rea), ',', '.') || ';'
    || v_chif || ';' || v_sauv);
  UTL_FILE.FCLOSE(v_fic);

  DBMS_OUTPUT.PUT_LINE('Mode ' || '&1' || ': detected after ' || NVL(TO_CHAR(v_det), 'never')
    || ' s, encrypted ' || v_chif || ', saved ' || v_sauv);
END;
/

SELECT mode_nom, seuil, reaction_auto AS react, detection_sec AS detect_s,
       reaction_sec AS react_s, docs_chiffres AS chiffres, docs_sauves AS sauves
FROM resultats_modes ORDER BY id_mesure;

SPOOL OFF

-- Go back to SYSDBA
CONNECT / AS SYSDBA
