-- ============================================================
-- T3_06_test_rapide.sql
-- Quick detection test: one statement touching 600 rows (data unchanged)
-- Run as SYSDBA after T3_03_reset_monitoring.sql
-- ============================================================
SET LINESIZE 200 PAGESIZE 100
COL heure FORMAT A10
COL utilisateur FORMAT A12
COL texte_sql FORMAT A75

SPOOL logs\T3_06_test_rapide.log

CONNECT app_compta/"App#2026"@localhost:1521/orclpdb
SHOW USER

-- 600 rows in one statement, above the threshold of 500 (montant = montant: no data change)
UPDATE shield_owner.factures SET montant = montant WHERE id_facture <= 600;
COMMIT;

CONNECT shield_admin/"Admin#2026"@localhost:1521/orclpdb
SHOW USER

-- The alert must now show the real UPDATE statement
SELECT TO_CHAR(date_alerte, 'HH24:MI:SS') AS heure, utilisateur,
       lignes_fenetre, seuil, sql_id, SUBSTR(texte_sql, 1, 75) AS texte_sql
FROM alertes ORDER BY id_alerte;

-- Expect 0
SELECT COUNT(*) AS erreurs_monitor FROM erreurs_monitor;

SPOOL OFF

-- Go back to SYSDBA
CONNECT / AS SYSDBA
