# CURRENT_TASK (prepísané 2026-12-16, po uzavretí stabilizácie)

**Stav:** vetva `feature/personal-v1` nad `origin/main` (`0cafb87`), lokálne commity, **nepushnuté, nenasadené**. Personál, akadémia a ostatné vypínače ostávajú VYP. Práca je zastavená a čaká na výsledok produkčnej diagnostiky.

## Hotové v tejto etape
- Personál V1 začlenený (vypnutý flagom), vek klubu opravený na skutočnú registráciu (`docs/personal/PERSONAL_VEK_KLUBU.md`).
- Osirotená `SponsorCatalog` odstránená, všetky testy zelené (typecheck, engine 139, i18n 7×1109, web TS 77/77, SQL 29/29, rollback 16/0).
- 14 SQL skriptov beží pod pevným testovacím časom (`supabase/tests/fixed_clock.sh`, iba testovací Postgres).
- Diagnostika `supabase/diagnostics/PRODUKCIA_DIAGNOSTIKA_LEN_CITANIE.sql` (len čítanie; [POTVRDENÉ históriou] vs [ODHAD z objektov]).
- Report: `docs/STABILIZACIA_REPORT_2026-12-16.md`. Stav po systémoch: `docs/BIBLIA_PROJEKTU.md` kap. 0.

## Čaká na majiteľa
1. Spustiť diagnostiku v Supabase SQL Editore a poslať výstup. Až podľa neho sa označí, čo je v produkcii.
2. Podľa riadkov „vek klubov“ rozhodnúť, či treba ručne opraviť `profiles.created_at` starších účtov.
3. Mriežka „dokončeného týždňa“ pre vek klubu (od najbližšieho pondelka) – ponechaná.

## Nezačaté (zámerne)
Nové bonusy personálu, redizajn Zázemia, Skauting, Bicykle a vybavenie, ekonomika, napojenie pretekového enginu, postup/zostup (existuje iba háčik `staff_apply_league_change`).
