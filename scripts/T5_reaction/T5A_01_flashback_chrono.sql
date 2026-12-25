-- ============================================================
-- T5A_01_flashback_chrono.sql  (T5-A)
-- Restauration FLASHBACK TABLE chronometree : 5 essais (attaque -> restauration -> verification)
-- Lance en SYSDBA ; se reconnecte ensuite en shield_owner.
-- ============================================================
DEFINE pdb = freepdb1
SET LINESIZE 150
ALTER SESSION SET CONTAINER = &pdb;

-- Droit de lire le SCN courant
GRANT EXECUTE ON SYS.DBMS_FLASHBACK TO shield_owner;

CONNECT shield_owner/"Owner#2026"@localhost:1521/&pdb
SHOW USER
SET SERVEROUTPUT ON

CREATE TABLE mesures_flashback (
  essai             NUMBER,
  lignes_modifiees  NUMBER,
  duree_attaque_s   NUMBER(8,2),
  duree_flashback_s NUMBER(8,2),
  docs_integres     NUMBER,
  docs_total        NUMBER,
  somme_avant       NUMBER(14,2),
  somme_apres       NUMBER(14,2)
);

DECLARE
  v_scn NUMBER;
  v_c0  PLS_INTEGER;
  v_att NUMBER;
  v_fb  NUMBER;
  v_tot NUMBER;
  v_ok  NUMBER;
  v_nd  NUMBER;
  v_s0  NUMBER;
  v_s1  NUMBER;
BEGIN
  FOR i IN 1 .. 5 LOOP
    SELECT SUM(montant) INTO v_s0 FROM factures;
    -- point de restauration : SCN juste avant l'attaque
    v_scn := DBMS_FLASHBACK.GET_SYSTEM_CHANGE_NUMBER;

    -- attaque simulee (centisecondes -> secondes)
    v_c0 := DBMS_UTILITY.GET_TIME;
    v_tot := 0;
    UPDATE clients SET nom = 'LOCKED_' || id_client,
                       email = 'locked' || id_client || '@ransom.invalid';
    v_tot := v_tot + SQL%ROWCOUNT;
    UPDATE factures SET montant = 0, statut = 'ANNULEE';
    v_tot := v_tot + SQL%ROWCOUNT;
    UPDATE documents SET contenu = TO_BLOB(DBMS_CRYPTO.RANDOMBYTES(2000));
    v_tot := v_tot + SQL%ROWCOUNT;
    COMMIT;
    v_att := (DBMS_UTILITY.GET_TIME - v_c0) / 100;

    -- restauration chronometree
    v_c0 := DBMS_UTILITY.GET_TIME;
    EXECUTE IMMEDIATE 'FLASHBACK TABLE clients, factures, documents TO SCN ' || v_scn;
    v_fb := (DBMS_UTILITY.GET_TIME - v_c0) / 100;

    -- verification d'integrite
    SELECT COUNT(*) INTO v_ok FROM documents
     WHERE empreinte = RAWTOHEX(DBMS_CRYPTO.HASH(contenu, 4));
    SELECT COUNT(*) INTO v_nd FROM documents;
    SELECT SUM(montant) INTO v_s1 FROM factures;

    INSERT INTO mesures_flashback
    VALUES (i, v_tot, v_att, v_fb, v_ok, v_nd, v_s0, v_s1);
    COMMIT;

    DBMS_OUTPUT.PUT_LINE('Essai ' || i || ' : attaque=' || v_att || ' s, flashback='
      || v_fb || ' s, integres=' || v_ok || '/' || v_nd);
  END LOOP;
END;
/

SELECT * FROM mesures_flashback ORDER BY essai;
SELECT COUNT(*) AS essais,
       ROUND(AVG(duree_flashback_s), 2) AS moyenne_s,
       MIN(duree_flashback_s) AS min_s,
       MAX(duree_flashback_s) AS max_s
FROM mesures_flashback;