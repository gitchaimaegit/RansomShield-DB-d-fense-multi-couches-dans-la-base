-- T6A_01_main.sql : prepare la mesure puis lance 5 essais (5 sessions differentes)
DEFINE pdb = freepdb1
SET LINESIZE 160
ALTER SESSION SET CONTAINER = &pdb;
GRANT SELECT ON shield_admin.alertes TO shield_owner;
GRANT EXECUTE ON SYS.DBMS_FLASHBACK TO shield_owner;

CONNECT shield_owner/"Owner#2026"@localhost:1521/&pdb
CREATE TABLE mesures_attaque_rapide (
  essai            NUMBER,
  lignes_modifiees NUMBER,
  t_honeytoken_s   NUMBER(8,3),
  t_seuil_s        NUMBER(8,3),
  t_fin_docs_s     NUMBER(8,3),
  t_fin_attaque_s  NUMBER(8,3),
  flashback_s      NUMBER(8,2),
  docs_integres    NUMBER,
  somme_apres      NUMBER(14,2)
);

@/tmp/T6A_00.sql 1
@/tmp/T6A_00.sql 2
@/tmp/T6A_00.sql 3
@/tmp/T6A_00.sql 4
@/tmp/T6A_00.sql 5

CONNECT shield_owner/"Owner#2026"@localhost:1521/&pdb
SELECT * FROM mesures_attaque_rapide ORDER BY essai;
SELECT ROUND(AVG(t_honeytoken_s),3) AS moy_honeytoken_s, ROUND(AVG(t_seuil_s),3) AS moy_seuil_s,
       ROUND(AVG(t_fin_docs_s),3) AS moy_fin_docs_s, ROUND(AVG(t_fin_attaque_s),3) AS moy_attaque_s,
       ROUND(AVG(flashback_s),2) AS moy_flashback_s
FROM mesures_attaque_rapide;