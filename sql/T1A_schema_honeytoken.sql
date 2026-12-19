-- =====================================================
-- T1-A : Schema DOCUMENTS/FACTURES + BLOB/BFILE + Honeytoken
-- Base : Oracle 26ai Free (Docker), PDB FREEPDB1
-- =====================================================

-- ---------- PARTIE 1 : en SYSDBA, dans la PDB ----------
-- (docker exec -it oracle sqlplus / as sysdba)
ALTER SESSION SET CONTAINER=FREEPDB1;

-- Schema proprietaire des donnees
CREATE USER shield_own IDENTIFIED BY "Own#2026" QUOTA UNLIMITED ON USERS;
GRANT CREATE SESSION, CREATE TABLE, CREATE SEQUENCE, CREATE PROCEDURE,
      CREATE TRIGGER, CREATE VIEW TO shield_own;

-- Repertoire Oracle pour les BFILE
-- (dossier cree avant dans le conteneur : /opt/oracle/docs)
CREATE OR REPLACE DIRECTORY docs_dir AS '/opt/oracle/docs';
GRANT READ ON DIRECTORY docs_dir TO shield_own;

-- ---------- PARTIE 2 : en tant que shield_own ----------
CONNECT shield_own/"Own#2026"@FREEPDB1

-- Table des documents : contenu en BLOB, fichier externe en BFILE
CREATE TABLE documents (
  doc_id     NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  titre      VARCHAR2(100) NOT NULL,
  type_doc   VARCHAR2(20),
  contenu    BLOB,
  fichier    BFILE,
  created_at DATE DEFAULT SYSDATE
);

-- Table des factures liees aux documents
CREATE TABLE factures (
  facture_id NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  doc_id     NUMBER REFERENCES documents(doc_id),
  client     VARCHAR2(80),
  montant    NUMBER(10,2),
  statut     VARCHAR2(10) DEFAULT 'EMISE',
  date_fact  DATE DEFAULT SYSDATE
);

-- Necessaire pour FLASHBACK TABLE
ALTER TABLE documents ENABLE ROW MOVEMENT;
ALTER TABLE factures  ENABLE ROW MOVEMENT;

-- HONEYTOKEN : table leurre, jamais utilisee par l'application
CREATE TABLE archive_factures_backup (
  id      NUMBER PRIMARY KEY,
  client  VARCHAR2(80),
  montant NUMBER(10,2)
);
INSERT INTO archive_factures_backup VALUES (1,'Client Leurre',9999.99);
COMMIT;

-- Journal des alertes honeytoken
CREATE TABLE honeytoken_alerts (
  alert_id   NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  alert_time TIMESTAMP DEFAULT SYSTIMESTAMP,
  table_name VARCHAR2(50),
  operation  VARCHAR2(10),
  db_user    VARCHAR2(50),
  sid        NUMBER,
  os_user    VARCHAR2(50),
  host       VARCHAR2(100)
);

-- Transaction autonome : l'alerte reste meme si l'attaquant fait ROLLBACK
CREATE OR REPLACE PROCEDURE log_honeytoken(p_tab VARCHAR2, p_op VARCHAR2) IS
  PRAGMA AUTONOMOUS_TRANSACTION;
BEGIN
  INSERT INTO honeytoken_alerts(table_name, operation, db_user, sid, os_user, host)
  VALUES (p_tab, p_op, SYS_CONTEXT('USERENV','SESSION_USER'),
          SYS_CONTEXT('USERENV','SID'), SYS_CONTEXT('USERENV','OS_USER'),
          SYS_CONTEXT('USERENV','HOST'));
  COMMIT;
END;
/

-- Tout DML sur le leurre declenche l'alerte
CREATE OR REPLACE TRIGGER trg_ht_archive
BEFORE INSERT OR UPDATE OR DELETE ON archive_factures_backup
BEGIN
  log_honeytoken('ARCHIVE_FACTURES_BACKUP',
    CASE WHEN INSERTING THEN 'INSERT'
         WHEN UPDATING  THEN 'UPDATE'
         ELSE 'DELETE' END);
END;
/
SHOW ERRORS

-- ---------- PARTIE 3 : tests ----------
-- Test BFILE
INSERT INTO documents(titre,type_doc,fichier)
VALUES ('Contrat 1','TXT',BFILENAME('DOCS_DIR','contrat1.txt'));

-- Test honeytoken (puis ROLLBACK : l'alerte doit rester)
UPDATE archive_factures_backup SET montant=0;
ROLLBACK;
SELECT alert_id, table_name, operation, db_user, sid FROM honeytoken_alerts;