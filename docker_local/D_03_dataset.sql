-- ============================================================
-- T1_05_dataset.sql
-- Fill the tables with test data and record baseline figures
-- Run as SYSDBA: sqlplus / as sysdba (the script reconnects as shield_owner)
-- ============================================================
SET LINESIZE 200 PAGESIZE 100
SET SERVEROUTPUT ON
COL info FORMAT A45
COL extrait FORMAT A45

SPOOL /tmp/T1_05_dataset.log

-- 1. Connect as the schema owner, inside the pluggable database
CONNECT shield_owner/"Owner#2026"@localhost:1521/freepdb1
SHOW USER

-- 2. Insert the data in one PL/SQL block
BEGIN
  -- 500 customers
  FOR i IN 1..500 LOOP
    INSERT INTO clients (id_client, nom, email)
    VALUES (i, 'Client_' || i, 'client' || i || '@exemple.ma');
  END LOOP;

  -- 2000 invoices spread randomly over the customers
  FOR i IN 1..2000 LOOP
    INSERT INTO factures (id_facture, id_client, montant, statut)
    VALUES (i,
            TRUNC(DBMS_RANDOM.VALUE(1, 501)),
            ROUND(DBMS_RANDOM.VALUE(100, 9000), 2),
            CASE MOD(i, 3) WHEN 0 THEN 'PAYEE' WHEN 1 THEN 'EMISE' ELSE 'ANNULEE' END);
  END LOOP;

  -- 2000 documents: readable text of 2000 bytes (SQL RAW limit) in the BLOB (low entropy)
  FOR i IN 1..2000 LOOP
    INSERT INTO documents (id_doc, id_facture, nom_fichier, contenu)
    VALUES (i, i, 'facture_' || i || '.pdf',
            UTL_RAW.CAST_TO_RAW(RPAD('FACTURE ' || i || ' - contenu lisible ', 2000, 'texte ')));
  END LOOP;

  COMMIT;
  DBMS_OUTPUT.PUT_LINE('Dataset inserted and committed');
END;
/

-- 3. Verification: number of rows per table (expect 500 / 2000 / 2000)
SELECT 'CLIENTS' AS info, COUNT(*) AS n FROM clients
UNION ALL SELECT 'FACTURES',  COUNT(*) FROM factures
UNION ALL SELECT 'DOCUMENTS', COUNT(*) FROM documents;

-- 4. Verification: the BLOBs hold readable text (first 40 characters)
SELECT id_doc,
       UTL_RAW.CAST_TO_VARCHAR2(DBMS_LOB.SUBSTR(contenu, 40, 1)) AS extrait
FROM documents
WHERE id_doc <= 3;

-- 5. Baseline figures before any attack (reused in T6 to count lost rows)
SELECT COUNT(*)                          AS nb_factures,
       SUM(montant)                      AS somme_montants,
       COUNT(CASE WHEN statut = 'PAYEE' THEN 1 END) AS nb_payees
FROM factures;

SELECT COUNT(*)                          AS nb_documents,
       SUM(DBMS_LOB.GETLENGTH(contenu))  AS octets_total
FROM documents;

SPOOL OFF
