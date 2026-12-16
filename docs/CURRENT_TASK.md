# CURRENT_TASK (prepísané 2026-12-16)

**Stabilizácia po audite.** Vetva `feature/personal-v1` (nad `origin/main` = `0cafb87`), tri lokálne commity, **nepushnuté, nenasadené**:
1. Personál V1 (vypnutý flagom `staff_settings.enabled`, nezávislý od akadémie) – migrácie `20261202_07`, `_08`.
2. Stabilizácia testov: `supabase/tests/fixed_clock.sh` (libfaketime, štart 2026-12-02) pre `academy_departure`, `academy_races`; `sponsors_fixes` má dátumovo nezávislý výber týždňa. Pravidlá hry sa nemenili.
3. Dokumentácia + produkčná diagnostika `supabase/diagnostics/PRODUKCIA_DIAGNOSTIKA_LEN_CITANIE.sql` (jeden SELECT, OK/WARN/FAIL, bez osobných údajov, otestovaný v READ ONLY transakcii na prázdnej / základnej / plnej DB).

## Čaká na rozhodnutie majiteľa
- **`sponsors/catalog.test.ts` (staršia chyba, nie z personálu):** test vyžaduje, aby `components/sponsors/SponsorCatalog.tsx` neexistoval (stránka katalóg už nevypisuje). Komponent je osirotený a má vlastný prechádzajúci test `SponsorCatalog.test.tsx`. Jediná oprava = zmazať komponent + jeho test; bez schválenia sa nerobí (nemažú sa testy).
- Pre `s1o5_revert_procedure.test.sh`: padá iba tento jediný TS krok (rovnaký na čistom `origin/main`). Skript MENÍ strom, spúšťať len ako root na KÓPII.
- Z produkcie: spustiť diagnostiku v Supabase SQL Editore a poslať výstup (bez úprav). Až podľa neho sa môže v Biblii označiť čokoľvek ako „overené v produkcii“.

## Nezačaté (zámerne)
Nové bonusy personálu, redizajn Zázemia, Skauting, Bicykle a vybavenie, napojenie pretekového enginu, postup/zostup (existuje iba háčik `staff_apply_league_change`).

Stav po systémoch: `docs/BIBLIA_PROJEKTU.md` kap. 0.
