-- ============================================================
-- T1_06_honeytoken_empreintes.sql  (T1-A)
-- Empreintes SHA-256 + table leurre (honeytoken) dans shield_owner
-- Pre-requis : GRANT EXECUTE ON SYS.DBMS_CRYPTO TO shield_owner (SYSDBA)
-- ============================================================
DEFINE pdb = freepdb1
CONNECT shield_owner/"Owner#2026"@localhost:1521/&pdb

-- Empreintes de reference (verification d'integrite apres restauration, T5)
UPDATE documents SET empreinte = RAWTOHEX(DBMS_CRYPTO.HASH(contenu, 4));
COMMIT;

-- HONEYTOKEN : table leurre qui ressemble a une vraie table de factures
CREATE TABLE archive_factures_backup (
  id_facture NUMBER PRIMARY KEY,
  id_client  NUMBER,
  montant    NUMBER(10,2),
  statut     VARCHAR2(10)
);
INSERT INTO archive_factures_backup VALUES (1, 1, 9999.99, 'PAYEE');
INSERT INTO archive_factures_backup VALUES (2, 2, 8888.88, 'PAYEE');
COMMIT;
ALTER TABLE archive_factures_backup ENABLE ROW MOVEMENT;

-- Journal des alertes honeytoken
CREATE TABLE honeytoken_alerts (
  alert_time TIMESTAMP DEFAULT SYSTIMESTAMP,
  table_name VARCHAR2(50),
  operation  VARCHAR2(10),
  db_user    VARCHAR2(50),
  sid        NUMBER,
  host       VARCHAR2(100)
);

-- Transaction autonome : l'alerte survit au ROLLBACK de l'attaquant
CREATE OR REPLACE PROCEDURE log_honeytoken(p_tab VARCHAR2, p_op VARCHAR2) IS
  PRAGMA AUTONOMOUS_TRANSACTION;
BEGIN
  INSERT INTO honeytoken_alerts(table_name, operation, db_user, sid, host)
  VALUES (p_tab, p_op, SYS_CONTEXT('USERENV','SESSION_USER'),
          SYS_CONTEXT('USERENV','SID'), SYS_CONTEXT('USERENV','HOST'));
  COMMIT;
END;
/
CREATE OR REPLACE TRIGGER trg_ht_archive
BEFORE INSERT OR UPDATE OR DELETE ON archive_factures_backup
BEGIN
  log_honeytoken('ARCHIVE_FACTURES_BACKUP',
    CASE WHEN INSERTING THEN 'INSERT' WHEN UPDATING THEN 'UPDATE' ELSE 'DELETE' END);
END;
/
SHOW ERRORS