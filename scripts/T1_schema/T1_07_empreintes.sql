-- ============================================================
-- T1_07_empreintes.sql
-- Store a SHA-256 hash of every document (integrity check after a restore)
-- Run as SYSDBA: sqlplus / as sysdba
-- ============================================================
SET LINESIZE 200 PAGESIZE 100
COL empreinte FORMAT A24

SPOOL logs\T1_07_empreintes.log

ALTER SESSION SET CONTAINER = ORCLPDB;
GRANT EXECUTE ON SYS.DBMS_CRYPTO TO shield_owner;

CONNECT shield_owner/"Owner#2026"@localhost:1521/orclpdb
SHOW USER

-- Type 4 = SHA-256; the hex form has 64 characters, which fits the column
UPDATE documents SET empreinte = RAWTOHEX(DBMS_CRYPTO.HASH(contenu, 4));
COMMIT;

-- Expect 2000 hashes, 2000 distinct, length 64
SELECT COUNT(empreinte) AS nb_empreintes,
       COUNT(DISTINCT empreinte) AS nb_distinctes,
       MIN(LENGTH(empreinte)) AS longueur
FROM documents;

SELECT id_doc, SUBSTR(empreinte, 1, 20) || '...' AS empreinte
FROM documents WHERE id_doc <= 3;

SPOOL OFF

-- Go back to SYSDBA
CONNECT / AS SYSDBA
