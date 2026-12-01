# CURRENT_TASK

Mládežnícka akadémia – etapy 1–5 HOTOVÉ a otestované lokálne (nič nenasadené). Vypínač `academy_settings.enabled` je VYP. Základ etáp 1–4 schválený 2026-12-01, opravy 1–6 hotové.
Čaká sa na kontrolu manažéra projektu: `docs/akademia/AKADEMIA_IMPLEMENTACIA_REPORT.md` (sekcia Etapa 5). Etapy 6–8 sa NEZAČÍNAJÚ bez jeho súhlasu.

Ďalšie kroky po súhlase: etapa 6 (odchod, nástupca – nástupca trénuje aj po limite, ale nepreteká; stĺpec `is_successor` už existuje), 7 (trh), 8 (záverečné testovanie + opakovaná simulácia).
Otvorené: spustiť read-only diagnostiku `supabase/diagnostics/academy/PRED_NASADENIM_diagnostika.sql` na produkcii (kalendár V2 neoverený), schváliť testovacie pravidlo poradia (OVR po týždni) a to, že každý štartujúci Tour dokončí (dnf/dns nemá mechaniku), ekonomika (ceny vylepšení) neschválená.
Migrácie: `20261130_01` … `_04`; testy: `supabase/tests/{facility_scale_15,academy_foundation,academy_training,academy_races}.test.sh`, TS: `node apps/web/scripts/run-tests.mjs`.
