-- ============================================================
-- T6_04_dashboard.sql
-- Comparison dashboard of the three defence modes + summary sentence
-- Run as SYSDBA: sqlplus / as sysdba
-- ============================================================
SET LINESIZE 200 PAGESIZE 100
SET SERVEROUTPUT ON
COL mode_nom FORMAT A14
COL detection FORMAT A10
COL reaction FORMAT A10

SPOOL logs\T6_04_dashboard.log

CONNECT shield_admin/"Admin#2026"@localhost:1521/orclpdb
SET SERVEROUTPUT ON
SHOW USER

-- 1. Latest measure of each mode, with percentages
SELECT mode_nom,
       seuil AS seuil_min,
       NVL(TO_CHAR(detection_sec), 'never') AS detection,
       NVL(TO_CHAR(reaction_sec), 'none')   AS reaction,
       docs_chiffres AS perdus,
       docs_sauves   AS sauves,
       ROUND(100 * docs_chiffres / (docs_chiffres + docs_sauves), 1) AS pct_perdus,
       ROUND(100 * docs_sauves   / (docs_chiffres + docs_sauves), 1) AS pct_sauves
FROM resultats_modes
WHERE id_mesure IN (SELECT MAX(id_mesure) FROM resultats_modes GROUP BY mode_nom)
ORDER BY id_mesure;

-- 2. Summary sentence of the full defence (used at the end of the demo)
DECLARE
  v_det NUMBER; v_perdus NUMBER; v_sauves NUMBER;
BEGIN
  SELECT detection_sec, docs_chiffres, docs_sauves
    INTO v_det, v_perdus, v_sauves
    FROM resultats_modes
   WHERE id_mesure = (SELECT MAX(id_mesure) FROM resultats_modes WHERE mode_nom = 'RANSOMSHIELD');
  DBMS_OUTPUT.PUT_LINE('RansomShield: ' || v_sauves || ' documents saved / ' || v_perdus
    || ' lost, detected in ' || v_det || ' s');
END;
/

SPOOL OFF

-- Go back to SYSDBA
CONNECT / AS SYSDBA
