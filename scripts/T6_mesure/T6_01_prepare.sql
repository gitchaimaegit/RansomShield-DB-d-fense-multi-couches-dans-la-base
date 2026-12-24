-- ============================================================
-- T6_01_prepare.sql
-- Results table of the comparison (kept in the database)
-- Run as SYSDBA: sqlplus / as sysdba
-- ============================================================
SET LINESIZE 200 PAGESIZE 100
COL mode_nom FORMAT A16

SPOOL logs\T6_01_prepare.log

CONNECT shield_admin/"Admin#2026"@localhost:1521/orclpdb
SHOW USER

CREATE TABLE resultats_modes (
  id_mesure     NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  date_mesure   TIMESTAMP DEFAULT SYSTIMESTAMP NOT NULL,
  mode_nom      VARCHAR2(20) NOT NULL,
  seuil         NUMBER,
  reaction_auto NUMBER,
  detection_sec NUMBER,
  reaction_sec  NUMBER,
  docs_chiffres NUMBER,
  docs_sauves   NUMBER
);

SELECT table_name FROM user_tables WHERE table_name = 'RESULTATS_MODES';

SPOOL OFF

-- Go back to SYSDBA
CONNECT / AS SYSDBA
