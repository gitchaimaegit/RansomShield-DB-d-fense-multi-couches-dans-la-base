-- ============================================================
-- T1_04_tables.sql
-- Create the application tables in the shield_owner schema
-- Run as SYSDBA: sqlplus / as sysdba (the script reconnects as shield_owner)
-- ============================================================
SET LINESIZE 200 PAGESIZE 100
COL table_name FORMAT A15
COL constraint_name FORMAT A25
COL row_movement FORMAT A12

SPOOL /tmp/T1_04_tables.log

-- 1. Connect as the schema owner, inside the pluggable database
CONNECT shield_owner/"Owner#2026"@localhost:1521/freepdb1
SHOW USER

-- 2. Customers
CREATE TABLE clients (
  id_client  NUMBER        PRIMARY KEY,
  nom        VARCHAR2(80)  NOT NULL,
  email      VARCHAR2(120) NOT NULL UNIQUE,
  date_crea  DATE          DEFAULT SYSDATE NOT NULL
);

-- 3. Invoices (each invoice belongs to a customer)
CREATE TABLE factures (
  id_facture NUMBER        PRIMARY KEY,
  id_client  NUMBER        NOT NULL REFERENCES clients(id_client),
  montant    NUMBER(10,2)  NOT NULL CHECK (montant >= 0),
  statut     VARCHAR2(10)  DEFAULT 'EMISE' NOT NULL
             CHECK (statut IN ('EMISE','PAYEE','ANNULEE')),
  date_fact  DATE          DEFAULT SYSDATE NOT NULL
);

-- 4. Documents: the file content is stored in the database as a BLOB
CREATE TABLE documents (
  id_doc      NUMBER        PRIMARY KEY,
  id_facture  NUMBER        NOT NULL REFERENCES factures(id_facture),
  nom_fichier VARCHAR2(100) NOT NULL,
  contenu     BLOB,
  empreinte   VARCHAR2(64)
);

-- 5. Row movement is required by FLASHBACK TABLE (used in T5)
ALTER TABLE clients   ENABLE ROW MOVEMENT;
ALTER TABLE factures  ENABLE ROW MOVEMENT;
ALTER TABLE documents ENABLE ROW MOVEMENT;

-- 6. Verification: the three tables and their row movement setting
SELECT table_name, row_movement FROM user_tables ORDER BY table_name;

-- 7. Verification: primary keys, foreign keys and check constraints
SELECT table_name, constraint_name, constraint_type
FROM user_constraints
WHERE constraint_type IN ('P','R','C','U')
  AND constraint_name NOT LIKE 'SYS_C%' OR constraint_type IN ('P','R','U')
ORDER BY table_name, constraint_type;

SPOOL OFF
