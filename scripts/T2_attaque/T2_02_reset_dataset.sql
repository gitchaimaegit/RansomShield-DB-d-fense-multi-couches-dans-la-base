-- ============================================================
-- T2_02_reset_dataset.sql
-- Put the readable BLOB content back (testing convenience only)
-- Run as SYSDBA: sqlplus / as sysdba
-- ============================================================
SET LINESIZE 200 PAGESIZE 100
COL info FORMAT A40

SPOOL logs\T2_02_reset_dataset.log

CONNECT shield_owner/"Owner#2026"@localhost:1521/orclpdb
SHOW USER

-- Same text as in T1_05, rebuilt for each document
UPDATE documents
   SET contenu = UTL_RAW.CAST_TO_RAW(RPAD('FACTURE ' || id_doc || ' - contenu lisible ', 2000, 'texte '));
COMMIT;

SELECT 'LISIBLES' AS info, COUNT(*) AS n
FROM documents
WHERE DBMS_LOB.INSTR(contenu, UTL_RAW.CAST_TO_RAW('FACTURE'), 1, 1) = 1;

SPOOL OFF

-- Go back to SYSDBA so the next script starts from the CDB root
CONNECT / AS SYSDBA
