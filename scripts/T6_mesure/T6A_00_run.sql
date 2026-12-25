-- T6A_00_run.sql : un essai d'attaque rapide, mesure, restauration. Argument &1 = numero d'essai
CONNECT shield_owner/"Owner#2026"@localhost:1521/&pdb
SET SERVEROUTPUT ON
DECLARE
  v_essai  CONSTANT NUMBER := &1;
  v_scn    NUMBER;
  v_t0     TIMESTAMP;
  v_td     TIMESTAMP;
  v_tf     TIMESTAMP;
  v_hon    TIMESTAMP;
  v_seu    TIMESTAMP;
  v_lignes NUMBER := 0;
  v_c0     PLS_INTEGER;
  v_fb     NUMBER;
  v_ok     NUMBER;
  v_s1     NUMBER;
  r_hon    NUMBER;
  r_seu    NUMBER;
  r_td     NUMBER;
  r_tf     NUMBER;
  FUNCTION sec(a TIMESTAMP, b TIMESTAMP) RETURN NUMBER IS
    d INTERVAL DAY TO SECOND := b - a;
  BEGIN
    RETURN ROUND(EXTRACT(SECOND FROM d) + 60 * EXTRACT(MINUTE FROM d), 3);
  END;
BEGIN
  v_scn := DBMS_FLASHBACK.GET_SYSTEM_CHANGE_NUMBER;
  v_t0  := SYSTIMESTAMP;
  -- meme ordre que l'attaque rapide : table leurre, clients, documents, factures
  UPDATE archive_factures_backup SET montant = 0;
  v_lignes := v_lignes + SQL%ROWCOUNT;
  UPDATE clients SET nom = 'LOCKED_' || id_client, email = 'locked' || id_client || '@ransom.invalid';
  v_lignes := v_lignes + SQL%ROWCOUNT;
  UPDATE documents SET contenu = TO_BLOB(DBMS_CRYPTO.RANDOMBYTES(2000));
  v_lignes := v_lignes + SQL%ROWCOUNT;
  v_td := SYSTIMESTAMP;
  UPDATE factures SET montant = 0, statut = 'ANNULEE';
  v_lignes := v_lignes + SQL%ROWCOUNT;
  v_tf := SYSTIMESTAMP;
  COMMIT;

  -- moments des detections (relatifs au debut de l'attaque)
  SELECT MIN(alert_time) INTO v_hon FROM honeytoken_alerts WHERE alert_time >= v_t0;
  SELECT MIN(date_alerte) INTO v_seu FROM shield_admin.alertes
   WHERE niveau = 'ALERTE' AND utilisateur = 'SHIELD_OWNER' AND date_alerte >= v_t0;
  r_hon := sec(v_t0, v_hon);
  r_seu := sec(v_t0, v_seu);
  r_td  := sec(v_t0, v_td);
  r_tf  := sec(v_t0, v_tf);

  -- restauration chronometree
  v_c0 := DBMS_UTILITY.GET_TIME;
  EXECUTE IMMEDIATE 'FLASHBACK TABLE archive_factures_backup, clients, factures, documents TO SCN ' || v_scn;
  v_fb := (DBMS_UTILITY.GET_TIME - v_c0) / 100;

  SELECT COUNT(*) INTO v_ok FROM documents WHERE empreinte = RAWTOHEX(DBMS_CRYPTO.HASH(contenu, 4));
  SELECT SUM(montant) INTO v_s1 FROM factures;

  INSERT INTO mesures_attaque_rapide
  VALUES (v_essai, v_lignes, r_hon, r_seu, r_td, r_tf, v_fb, v_ok, v_s1);
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('Essai ' || v_essai || ' termine');
END;
/