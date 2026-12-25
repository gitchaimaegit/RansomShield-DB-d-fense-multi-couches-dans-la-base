-- ============================================================
-- T3_04_resultats.sql
-- Detection results after an attack: events, rate per minute, alerts, detection delay
-- Run as SYSDBA: sqlplus / as sysdba
-- ============================================================
SET LINESIZE 200 PAGESIZE 100
COL minute FORMAT A8
COL heure FORMAT A10
COL utilisateur FORMAT A12
COL texte_sql FORMAT A60

SPOOL logs\T3_04_resultats.log

CONNECT shield_admin/"Admin#2026"@localhost:1521/orclpdb
SHOW USER

-- 1. Total of statements and rows seen by the triggers
SELECT COUNT(*) AS nb_evenements, SUM(nb_lignes) AS lignes_total,
       TO_CHAR(MIN(date_evt), 'HH24:MI:SS') AS premier,
       TO_CHAR(MAX(date_evt), 'HH24:MI:SS') AS dernier
FROM evenements_dml;

-- 2. Rows modified per minute (indicator compared with the threshold)
SELECT TO_CHAR(date_evt, 'HH24:MI') AS minute, utilisateur, SUM(nb_lignes) AS lignes
FROM evenements_dml
GROUP BY TO_CHAR(date_evt, 'HH24:MI'), utilisateur
ORDER BY 1;

-- 3. Alerts raised
SELECT TO_CHAR(date_alerte, 'HH24:MI:SS') AS heure, utilisateur,
       lignes_fenetre, seuil, sql_id
FROM alertes ORDER BY id_alerte;

-- 4. Statement captured from V$SQL with the first alert
SELECT SUBSTR(texte_sql, 1, 60) AS texte_sql FROM alertes WHERE ROWNUM = 1;

-- 5. Detection delay: seconds between the first modification and the first alert
SELECT ROUND(EXTRACT(SECOND FROM (a.d - e.d)) + 60 * EXTRACT(MINUTE FROM (a.d - e.d)), 1)
         AS secondes_avant_alerte
FROM (SELECT MIN(date_alerte) d FROM alertes) a,
     (SELECT MIN(date_evt)    d FROM evenements_dml) e;

-- 6. Errors of the monitoring code itself (expect 0)
SELECT COUNT(*) AS erreurs_monitor FROM erreurs_monitor;

SPOOL OFF

-- Go back to SYSDBA so the next script starts from the CDB root
CONNECT / AS SYSDBA
