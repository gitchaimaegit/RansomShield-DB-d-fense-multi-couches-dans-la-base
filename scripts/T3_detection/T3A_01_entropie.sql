-- ============================================================
-- T3A_01_entropie.sql  (T3-A)
-- Detection par entropie de Shannon des BLOB (donnees chiffrees ~ 8 bits/octet)
-- Lance en SYSDBA ; se reconnecte ensuite en shield_admin.
-- ============================================================
DEFINE pdb = freepdb1
SET LINESIZE 150
ALTER SESSION SET CONTAINER = &pdb;

-- Le defenseur doit pouvoir LIRE les documents (lecture seule)
GRANT SELECT ON shield_owner.documents TO shield_admin;

CONNECT shield_admin/"Admin#2026"@localhost:1521/&pdb
SHOW USER
SET SERVEROUTPUT ON

-- Seuils modifiables (meme table que les seuils de T3-B)
INSERT INTO seuils VALUES ('ENTROPIE_MAX', 7, 'Entropie (bits/octet) au-dela de laquelle un BLOB est juge chiffre');
INSERT INTO seuils VALUES ('ENTROPIE_RATIO_PCT', 30, 'Pourcentage de BLOB chiffres dans l''echantillon declenchant l''alerte');
INSERT INTO seuils VALUES ('ENTROPIE_ECHANTILLON', 100, 'Nombre de documents echantillonnes a chaque verification');
COMMIT;

-- Historique des mesures
CREATE TABLE mesures_entropie (
  date_mesure      TIMESTAMP DEFAULT SYSTIMESTAMP NOT NULL,
  nb_echantillon   NUMBER,
  entropie_moyenne NUMBER(6,3),
  nb_chiffres      NUMBER,
  ratio_pct        NUMBER(5,1),
  alerte           VARCHAR2(3)
);

-- Entropie de Shannon d'un BLOB : H = - somme( p * log2(p) ), sur les 2000 premiers octets
CREATE OR REPLACE FUNCTION entropie_blob(p_blob IN BLOB) RETURN NUMBER IS
  TYPE t_freq IS TABLE OF PLS_INTEGER INDEX BY PLS_INTEGER;
  v_freq t_freq;
  v_raw  RAW(2000);
  v_len  PLS_INTEGER;
  v_b    PLS_INTEGER;
  v_p    NUMBER;
  v_h    NUMBER := 0;
BEGIN
  IF p_blob IS NULL OR DBMS_LOB.GETLENGTH(p_blob) = 0 THEN
    RETURN 0;
  END IF;
  v_raw := DBMS_LOB.SUBSTR(p_blob, 2000, 1);
  v_len := UTL_RAW.LENGTH(v_raw);
  -- frequence de chaque valeur d'octet (0..255)
  FOR i IN 1 .. v_len LOOP
    v_b := TO_NUMBER(RAWTOHEX(UTL_RAW.SUBSTR(v_raw, i, 1)), 'XX');
    IF v_freq.EXISTS(v_b) THEN
      v_freq(v_b) := v_freq(v_b) + 1;
    ELSE
      v_freq(v_b) := 1;
    END IF;
  END LOOP;
  -- somme de Shannon
  v_b := v_freq.FIRST;
  WHILE v_b IS NOT NULL LOOP
    v_p := v_freq(v_b) / v_len;
    v_h := v_h - v_p * LOG(2, v_p);
    v_b := v_freq.NEXT(v_b);
  END LOOP;
  RETURN ROUND(v_h, 3);
END entropie_blob;
/
SHOW ERRORS

-- Verification : echantillonne des documents, mesure, journalise et alerte
CREATE OR REPLACE PROCEDURE verifier_entropie AS
  v_ech    NUMBER;
  v_max    NUMBER;
  v_ratio  NUMBER;
  v_n      NUMBER := 0;
  v_chif   NUMBER := 0;
  v_somme  NUMBER := 0;
  v_h      NUMBER;
  v_pct    NUMBER;
  v_alerte VARCHAR2(3) := 'NON';
BEGIN
  SELECT valeur INTO v_ech   FROM seuils WHERE nom = 'ENTROPIE_ECHANTILLON';
  SELECT valeur INTO v_max   FROM seuils WHERE nom = 'ENTROPIE_MAX';
  SELECT valeur INTO v_ratio FROM seuils WHERE nom = 'ENTROPIE_RATIO_PCT';

  FOR r IN (SELECT contenu FROM shield_owner.documents
             ORDER BY DBMS_RANDOM.VALUE FETCH FIRST v_ech ROWS ONLY) LOOP
    v_h := entropie_blob(r.contenu);
    v_n := v_n + 1;
    v_somme := v_somme + v_h;
    IF v_h > v_max THEN
      v_chif := v_chif + 1;
    END IF;
  END LOOP;

  v_pct := ROUND(100 * v_chif / GREATEST(v_n, 1), 1);

  IF v_pct >= v_ratio THEN
    v_alerte := 'OUI';
    INSERT INTO alertes (niveau, lignes_fenetre, seuil, texte_sql)
    VALUES ('ENTROPIE', v_chif, v_ratio,
            'Entropie > ' || v_max || ' sur ' || v_pct || '% des documents echantillonnes');
  END IF;

  INSERT INTO mesures_entropie (nb_echantillon, entropie_moyenne, nb_chiffres, ratio_pct, alerte)
  VALUES (v_n, ROUND(v_somme / GREATEST(v_n, 1), 3), v_chif, v_pct, v_alerte);
  COMMIT;

  DBMS_OUTPUT.PUT_LINE('Echantillon=' || v_n || ' entropie_moy=' ||
    ROUND(v_somme / GREATEST(v_n, 1), 3) || ' chiffres=' || v_chif ||
    ' (' || v_pct || '%) alerte=' || v_alerte);
END verifier_entropie;
/
SHOW ERRORS

-- Test 1 : donnees saines (l'alerte doit rester a NON)
EXEC verifier_entropie
SELECT date_mesure, nb_echantillon, entropie_moyenne, nb_chiffres, ratio_pct, alerte
FROM mesures_entropie;