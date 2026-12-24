-- ============================================================
-- T5_04_resultats.sql
-- Results of the automatic reaction
-- Run as SYSDBA: sqlplus / as sysdba
-- ============================================================
SET LINESIZE 200 PAGESIZE 100
COL utilisateur FORMAT A12
COL point_restauration FORMAT A24
COL username FORMAT A15
COL account_status FORMAT A15

SPOOL logs\T5_04_resultats.log

CONNECT shield_admin/"Admin#2026"@localhost:1521/orclpdb
SHOW USER

-- 1. The incident recorded by the automatic reaction
SELECT utilisateur, compte_verrouille AS verrou, session_tuee AS tuee,
       lignes_vues, docs_chiffres, scn_reaction, scn_point, point_restauration
FROM incidents ORDER BY id_incident;

-- 2. Timeline: first modification, alert, reaction (seconds after the first modification)
SELECT TO_CHAR(i.premier_dml, 'HH24:MI:SS') AS premiere_modif,
       TO_CHAR(a.date_alerte, 'HH24:MI:SS') AS alerte,
       TO_CHAR(i.date_reaction, 'HH24:MI:SS') AS reaction,
       ROUND(EXTRACT(SECOND FROM (i.date_reaction - i.premier_dml))
           + 60 * EXTRACT(MINUTE FROM (i.date_reaction - i.premier_dml)), 1) AS secondes_reaction
FROM incidents i JOIN alertes a ON a.sid = i.sid AND a.serial_no = i.serial_no;

-- 3. The application account is locked and has no session left
SELECT username, account_status FROM dba_users WHERE username = 'APP_COMPTA';
SELECT COUNT(*) AS sessions_app_compta FROM v$session WHERE username = 'APP_COMPTA';

-- 4. Damage at the end: documents encrypted vs saved
SELECT SUM(CASE WHEN DBMS_LOB.INSTR(contenu, UTL_RAW.CAST_TO_RAW('FACTURE'), 1, 1) = 0 THEN 1 ELSE 0 END) AS chiffres,
       SUM(CASE WHEN DBMS_LOB.INSTR(contenu, UTL_RAW.CAST_TO_RAW('FACTURE'), 1, 1) = 1 THEN 1 ELSE 0 END) AS sauves
FROM shield_owner.documents;

-- 5. The rolling restore points are frozen (job disabled)
SELECT job_name, enabled FROM user_scheduler_jobs;
SELECT name, scn, TO_CHAR(time, 'HH24:MI:SS') AS heure FROM v$restore_point ORDER BY scn;

-- 6. Errors of the monitoring code (expect 0)
SELECT COUNT(*) AS erreurs_monitor FROM erreurs_monitor;

SPOOL OFF

-- Go back to SYSDBA
CONNECT / AS SYSDBA
