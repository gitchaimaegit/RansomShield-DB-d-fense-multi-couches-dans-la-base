-- ============================================================
-- T5_08_integrite.sql
-- Integrity check against the SHA-256 hashes stored in T1_07
-- Run: @scripts\T5_reaction\T5_08_integrite.sql avant   (or: apres)
-- ============================================================
SET LINESIZE 200 PAGESIZE 100
COL username FORMAT A15
COL account_status FORMAT A15
COL job_name FORMAT A20

SPOOL logs\T5_08_integrite_&1..log

-- 1. Documents compared with their stored hash
CONNECT shield_owner/"Owner#2026"@localhost:1521/orclpdb
SHOW USER
SELECT COUNT(*) AS total,
       SUM(CASE WHEN RAWTOHEX(DBMS_CRYPTO.HASH(contenu, 4)) = empreinte THEN 1 ELSE 0 END) AS identiques,
       SUM(CASE WHEN RAWTOHEX(DBMS_CRYPTO.HASH(contenu, 4)) <> empreinte THEN 1 ELSE 0 END) AS alteres
FROM documents;

-- 2. Invoices compared with the baseline of T1_05 (2000 rows, total 9086439.06)
SELECT COUNT(*) AS nb_factures, SUM(montant) AS somme_montants FROM factures;

-- 3. State of the defence tables and of the rolling job
CONNECT shield_admin/"Admin#2026"@localhost:1521/orclpdb
SHOW USER
SELECT COUNT(*) AS incidents_en_base FROM incidents;
SELECT job_name, enabled FROM user_scheduler_jobs;

-- 4. State of the application account
CONNECT / AS SYSDBA
ALTER SESSION SET CONTAINER = ORCLPDB;
SELECT username, account_status FROM dba_users WHERE username = 'APP_COMPTA';

SPOOL OFF

-- Go back to SYSDBA at the root
CONNECT / AS SYSDBA
