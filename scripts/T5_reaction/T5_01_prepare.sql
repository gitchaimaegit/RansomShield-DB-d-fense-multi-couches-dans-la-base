-- ============================================================
-- T5_01_prepare.sql
-- Grants, incident table and reaction switch
-- Run as SYSDBA: sqlplus / as sysdba
-- ============================================================
SET LINESIZE 200 PAGESIZE 100
COL nom FORMAT A20
COL description FORMAT A60

SPOOL logs\T5_01_prepare.log

-- 1. The defender must be able to measure the damage on the data tables
CONNECT shield_owner/"Owner#2026"@localhost:1521/orclpdb
SHOW USER
GRANT SELECT ON documents TO shield_admin;
GRANT SELECT ON factures  TO shield_admin;

-- 2. Incident record (one row per automatic reaction)
CONNECT shield_admin/"Admin#2026"@localhost:1521/orclpdb
SHOW USER

CREATE TABLE incidents (
  id_incident        NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  date_reaction      TIMESTAMP DEFAULT SYSTIMESTAMP NOT NULL,
  sid                NUMBER,
  serial_no          NUMBER,
  utilisateur        VARCHAR2(30),
  premier_dml        TIMESTAMP,
  lignes_vues        NUMBER,
  docs_chiffres      NUMBER,
  scn_reaction       NUMBER,
  point_restauration VARCHAR2(30),
  scn_point          NUMBER,
  compte_verrouille  VARCHAR2(3),
  session_tuee       VARCHAR2(3)
);

-- 3. Switch: 1 = automatic reaction, 0 = alert only (used for the comparison in T6)
INSERT INTO seuils VALUES ('REACTION_AUTO', 1, '1 = kill + lock + restore point, 0 = alert only');
COMMIT;

SELECT nom, valeur, description FROM seuils ORDER BY nom;

SPOOL OFF

-- Go back to SYSDBA so the next script starts from the CDB root
CONNECT / AS SYSDBA
