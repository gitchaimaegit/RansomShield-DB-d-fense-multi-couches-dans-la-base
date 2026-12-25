-- ============================================================
-- T4A_01_score_risque.sql  (T4-A)
-- Score de risque composite 0-100 : lignes/min + entropie + honeytoken
-- Lance en SYSDBA ; se reconnecte ensuite en shield_admin.
-- ============================================================
DEFINE pdb = freepdb1
SET LINESIZE 150
ALTER SESSION SET CONTAINER = &pdb;

-- Le defenseur doit pouvoir lire le journal du honeytoken (lecture seule)
GRANT SELECT ON shield_owner.honeytoken_alerts TO shield_admin;

CONNECT shield_admin/"Admin#2026"@localhost:1521/&pdb
SHOW USER
SET SERVEROUTPUT ON

-- Poids et niveaux (modifiables sans toucher au code : calibration)
INSERT INTO seuils VALUES ('POIDS_LIGNES', 40, 'Poids du signal lignes modifiees (sur 100)');
INSERT INTO seuils VALUES ('POIDS_ENTROPIE', 40, 'Poids du signal entropie (sur 100)');
INSERT INTO seuils VALUES ('POIDS_HONEYTOKEN', 20, 'Poids du signal honeytoken (sur 100)');
INSERT INTO seuils VALUES ('SCORE_SURVEILLANCE', 30, 'Score a partir duquel le niveau est SURVEILLANCE');
INSERT INTO seuils VALUES ('SCORE_CRITIQUE', 60, 'Score a partir duquel le niveau est CRITIQUE');
COMMIT;

-- Historique des scores
CREATE TABLE scores_risque (
  date_score      TIMESTAMP DEFAULT SYSTIMESTAMP NOT NULL,
  lignes_fenetre  NUMBER,
  ratio_entropie  NUMBER(5,1),
  honeytoken      NUMBER(1),
  score           NUMBER(5,1),
  niveau          VARCHAR2(12),
  sid             NUMBER,
  serial_no       NUMBER,
  utilisateur     VARCHAR2(30)
);

-- Ratio instantane de documents a forte entropie (sans journaliser d'alerte)
CREATE OR REPLACE FUNCTION ratio_entropie_instant RETURN NUMBER IS
  v_ech  NUMBER;
  v_max  NUMBER;
  v_n    NUMBER := 0;
  v_chif NUMBER := 0;
BEGIN
  SELECT valeur INTO v_ech FROM seuils WHERE nom = 'ENTROPIE_ECHANTILLON';
  SELECT valeur INTO v_max FROM seuils WHERE nom = 'ENTROPIE_MAX';
  FOR r IN (SELECT contenu FROM shield_owner.documents
             ORDER BY DBMS_RANDOM.VALUE FETCH FIRST v_ech ROWS ONLY) LOOP
    v_n := v_n + 1;
    IF entropie_blob(r.contenu) > v_max THEN
      v_chif := v_chif + 1;
    END IF;
  END LOOP;
  RETURN ROUND(100 * v_chif / GREATEST(v_n, 1), 1);
END ratio_entropie_instant;
/
SHOW ERRORS

-- Calcul du score, journalisation et alerte CRITIQUE
CREATE OR REPLACE PROCEDURE calculer_score AS
  v_fen    NUMBER;
  v_seuil  NUMBER;
  p_l      NUMBER;
  p_e      NUMBER;
  p_h      NUMBER;
  s_surv   NUMBER;
  s_crit   NUMBER;
  v_lignes NUMBER := 0;
  v_sid    NUMBER;
  v_serial NUMBER;
  v_user   VARCHAR2(30);
  v_ratio  NUMBER;
  v_ht     NUMBER;
  v_score  NUMBER;
  v_niveau VARCHAR2(12);
  v_deja   NUMBER;
BEGIN
  SELECT valeur INTO v_fen   FROM seuils WHERE nom = 'FENETRE_SEC';
  SELECT valeur INTO v_seuil FROM seuils WHERE nom = 'LIGNES_PAR_MINUTE';
  SELECT valeur INTO p_l     FROM seuils WHERE nom = 'POIDS_LIGNES';
  SELECT valeur INTO p_e     FROM seuils WHERE nom = 'POIDS_ENTROPIE';
  SELECT valeur INTO p_h     FROM seuils WHERE nom = 'POIDS_HONEYTOKEN';
  SELECT valeur INTO s_surv  FROM seuils WHERE nom = 'SCORE_SURVEILLANCE';
  SELECT valeur INTO s_crit  FROM seuils WHERE nom = 'SCORE_CRITIQUE';

  -- Signal 1 : session la plus active dans la fenetre
  BEGIN
    SELECT total, sid, serial_no, utilisateur
      INTO v_lignes, v_sid, v_serial, v_user
      FROM (SELECT SUM(nb_lignes) AS total, sid, serial_no, MAX(utilisateur) AS utilisateur
              FROM evenements_dml
             WHERE date_evt > SYSTIMESTAMP - NUMTODSINTERVAL(v_fen, 'SECOND')
             GROUP BY sid, serial_no
             ORDER BY total DESC)
     WHERE ROWNUM = 1;
  EXCEPTION WHEN NO_DATA_FOUND THEN
    v_lignes := 0;
  END;

  -- Signal 2 : entropie des documents
  v_ratio := ratio_entropie_instant;

  -- Signal 3 : honeytoken touche dans la fenetre
  SELECT LEAST(COUNT(*), 1) INTO v_ht
    FROM shield_owner.honeytoken_alerts
   WHERE alert_time > SYSTIMESTAMP - NUMTODSINTERVAL(v_fen, 'SECOND');

  v_score := ROUND(LEAST(v_lignes / v_seuil, 1) * p_l
                 + LEAST(v_ratio / 100, 1) * p_e
                 + v_ht * p_h, 1);
  v_niveau := CASE WHEN v_score >= s_crit THEN 'CRITIQUE'
                   WHEN v_score >= s_surv THEN 'SURVEILLANCE'
                   ELSE 'NORMAL' END;

  INSERT INTO scores_risque (lignes_fenetre, ratio_entropie, honeytoken, score, niveau,
                             sid, serial_no, utilisateur)
  VALUES (v_lignes, v_ratio, v_ht, v_score, v_niveau, v_sid, v_serial, v_user);

  -- Une seule alerte CRITIQUE par fenetre
  IF v_niveau = 'CRITIQUE' THEN
    SELECT COUNT(*) INTO v_deja FROM alertes
     WHERE niveau = 'CRITIQUE'
       AND date_alerte > SYSTIMESTAMP - NUMTODSINTERVAL(v_fen, 'SECOND');
    IF v_deja = 0 THEN
      INSERT INTO alertes (niveau, sid, serial_no, utilisateur, lignes_fenetre, seuil, texte_sql)
      VALUES ('CRITIQUE', v_sid, v_serial, v_user, v_lignes, s_crit,
              'Score=' || v_score || ' lignes=' || v_lignes || ' entropie=' || v_ratio
              || '% honeytoken=' || v_ht);
    END IF;
  END IF;
  COMMIT;

  DBMS_OUTPUT.PUT_LINE('Score=' || v_score || ' niveau=' || v_niveau || ' (lignes=' || v_lignes
    || ' entropie=' || v_ratio || '% honeytoken=' || v_ht || ')');
END calculer_score;
/
SHOW ERRORS

-- Test sur donnees saines : le score doit etre bas
EXEC calculer_score
SELECT date_score, lignes_fenetre, ratio_entropie, honeytoken, score, niveau FROM scores_risque;