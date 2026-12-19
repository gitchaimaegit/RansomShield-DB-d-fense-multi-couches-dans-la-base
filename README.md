# RansomShield DB: in-database ransomware defence (Oracle 19c)

End-of-module project, M2I-MQL, Administration des BD - Oracle, Faculté des Sciences de Tétouan (2026/2027).

## Goal

Most anti-ransomware tools sit outside the database. This project builds a defence **inside Oracle 19c**: detect abnormal mass modification of data (simulated ransomware, no real malware), react automatically, and measure how much data is saved compared with no defence.

## Defence layers

| Layer | Idea |
|---|---|
| Decoy tables (honeytokens) | Any DML on a fake table raises an immediate alert |
| BLOB entropy | Sampled BLOBs with entropy close to 8 bits/byte look encrypted |
| Dynamic views + triggers | V$SESSION, V$SQL, V$SQLAREA... give rows modified per session and per minute |
| Composite risk score (0-100) | Combines rate, entropy, honeytoken hit, off-hours session |
| Graduated reaction | Alert, kill session, lock account, then Flashback or RMAN restore |
| Comparison dashboard | No defence vs simple threshold vs RansomShield |

## Repository structure

- `scripts/`: SQL and PL/SQL scripts, one folder per task (T1 to T6), run in numeric order
- `logs/`: SPOOL output of the executed scripts
- `screenshots/`: SQL*Plus captures used in the report
- `report/`: final report
- `sql/`: scripts of the other half of the team (tasks A)

## Prerequisites

- Oracle Database 19c Enterprise Edition (multitenant: CDB `ORCL`, PDB `ORCLPDB`)
- ARCHIVELOG mode, Fast Recovery Area and Flashback enabled (see `scripts/T1_schema`)
- SQL*Plus, run from the project root so relative paths work

## How to run

Start SQL*Plus from the project root, then run the scripts:

    sqlplus / as sysdba
    @scripts\T1_schema\T1_01_check_env.sql

Scripts are numbered (`T1_01`, `T1_02`, ...) and must be executed in that order. Each script writes a log in `logs/`.

## Team and workflow

Two people, two parts (A and B) of each task. Work is done on separate branches and merged through pull requests reviewed by the other member.

## Progress (part B)

- [x] T1_01 environment check
- [ ] T1: accounts, constraints, dataset, ARCHIVELOG / FRA / FLASHBACK
- [ ] T2: stealth attack simulation
- [ ] T3: detection (views, triggers, thresholds)
- [ ] T4: scheduler and guaranteed restore point
- [ ] T5: reaction and RMAN restore
- [ ] T6: dashboard and demo

## Disclaimer

The attack is a PL/SQL simulation on a test database. No malware is involved.
