-- ============================================================
-- T6_02_mode.sql
-- Put the database in one of the three defence modes
-- Run: @scripts\T6_mesure\T6_02_mode.sql 1   (1 = no defence, 2 = simple threshold, 3 = RansomShield)
-- ============================================================
SET LINESIZE 200 PAGESIZE 100
SET VERIFY OFF
COL trigger_name FORMAT A22
COL nom FORMAT A20

SPOOL logs\T6_02_mode_&1..log

-- 1. Triggers: disabled only in mode 1
CONNECT shield_owner/"Owner#2026"@localhost:1521/orclpdb
SHOW USER
BEGIN
  FOR t IN (SELECT trigger_name FROM user_triggers
             WHERE trigger_name IN ('TRG_SURV_DOCUMENTS', 'TRG_SURV_FACTURES')) LOOP
    EXECUTE IMMEDIATE 'ALTER TRIGGER ' || t.trigger_name ||
                      CASE WHEN &1 = 1 THEN ' DISABLE' ELSE ' ENABLE' END;
  END LOOP;
END;
/
SELECT trigger_name, status FROM user_triggers;

-- 2. Threshold and automatic reaction: simple threshold = 1500 and alert only
CONNECT shield_admin/"Admin#2026"@localhost:1521/orclpdb
SHOW USER
UPDATE seuils SET valeur = CASE &1 WHEN 2 THEN 1500 ELSE 500 END WHERE nom = 'LIGNES_PAR_MINUTE';
UPDATE seuils SET valeur = CASE &1 WHEN 3 THEN 1 ELSE 0 END WHERE nom = 'REACTION_AUTO';
COMMIT;
SELECT nom, valeur FROM seuils ORDER BY nom;

SPOOL OFF

-- Go back to SYSDBA
CONNECT / AS SYSDBA
