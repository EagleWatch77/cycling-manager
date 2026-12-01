# CURRENT_TASK

Mládežnícka akadémia – etapy 1–6 HOTOVÉ a prepínač tímov (vetva `feature/prepinac-timov`, zadanie z 2026-12-01) HOTOVÝ a otestovaný lokálne. NIČ nie je nasadené, vypínač `academy_settings.enabled` je VYP. Čaká na kontrolu manažéra projektu: `docs/akademia/AKADEMIA_IMPLEMENTACIA_REPORT.md` (sekcia „Prepínač tímov“ a jej predpoklady na potvrdenie).
Etapy 7–8 sa NEZAČÍNAJÚ bez súhlasu.

Ďalšie kroky po súhlase: etapa 7 (trh: odídení juniori v stave `departed` čakajú na prestupový trh; ceny/pokuty ešte NIE SÚ schválené), 8 (záverečné testovanie + opakovaná simulácia).
Otvorené: read-only diagnostika `supabase/diagnostics/academy/PRED_NASADENIM_diagnostika.sql` na produkcii (kalendár V2 neoverený), potvrdiť TESTOVACIE hodnoty výsledkov, ekonomika neschválená, automatické nahradenie hlavného jazdca je zámerne neaktívne (zmluvy), Rebríčky/Absolventi akadémie nie sú (bez funkcie).
Migrácie: `20261130_01` … `_05`, `20261201_06`; testy: `supabase/tests/{facility_scale_15,academy_foundation,academy_training,academy_races,academy_departure,academy_founding}.test.sh`, TS: `node apps/web/scripts/run-tests.mjs`.
