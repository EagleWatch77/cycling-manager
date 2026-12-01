# CURRENT_TASK

Mládežnícka akadémia – etapy 1–6 HOTOVÉ a otestované lokálne (nič nenasadené). Vypínač `academy_settings.enabled` je VYP. Etapa 5 a opravy 1–6 schválené 2026-12-01; úpravy etapy 5 (snímka pri registrácii, výsledky z atribútov a profilu etapy, ohraničené dokončovanie) a etapa 6 (vekový odchod, nástupca) čakajú na kontrolu manažéra projektu: `docs/akademia/AKADEMIA_IMPLEMENTACIA_REPORT.md`.
Etapy 7–8 sa NEZAČÍNAJÚ bez súhlasu.

Ďalšie kroky po súhlase: etapa 7 (trh: odídení juniori v stave `departed` čakajú na prestupový trh; ceny/pokuty ešte NIE SÚ schválené), 8 (záverečné testovanie + opakovaná simulácia).
Otvorené: spustiť read-only diagnostiku `supabase/diagnostics/academy/PRED_NASADENIM_diagnostika.sql` na produkcii (kalendár V2 neoverený), potvrdiť TESTOVACIE hodnoty výsledkov (amplitúda 4, váhy enginu, celkové poradie = súčet etáp, batch 20), ekonomika neschválená, automatické nahradenie hlavného jazdca je zámerne neaktívne (zmluvy).
Migrácie: `20261130_01` … `_05`; testy: `supabase/tests/{facility_scale_15,academy_foundation,academy_training,academy_races,academy_departure}.test.sh`, TS: `node apps/web/scripts/run-tests.mjs`.
