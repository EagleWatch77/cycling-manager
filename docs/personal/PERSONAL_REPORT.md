# Personál V1: záverečný report (lokálne, NENASADENÉ)

Vetva `feature/personal-v1` nad akadémiou a prepínačom tímov. Produkčná databáza ani web sa nemenili. Vypínač personálu je VYP a nezávislý od akadémie.

## Čo je hotové
- Databáza: migrácie `20261202_07_staff_foundation.sql`, `20261202_08_staff_league_hook.sql`; rollbacky a read-only diagnostika v `supabase/diagnostics/staff/`.
- Serverová logika: výpočet skúseností a platu z presných časov (riešenie A), ponuky (3 na odomknutú profesiu, nedeľná obnova Bratislava, nemenné), zamestnanie, výmena (atómová), prepustenie, nútený odchod pri zostupe k hernému dátumu.
- Web: `/staff` s kartami „Môj personál“ a „Trh personálu“, 7 jazykov (65 kľúčov), pri VYP pôvodná prázdna stránka.
- Dokumentácia: `PERSONAL_KONFIGURACIA.md`, `PERSONAL_NASADENIE.md`, `SIMULACIA_PERSONALU.md`, screenshoty (`screenshoty/`), `docs/DECISIONS_personal_append.md`, `docs/CURRENT_TASK.md`.

## Výsledky testov
| Test | Výsledok |
|---|---|
| `staff.test.sh` (SQL) | 200 passed, 0 failed |
| parita TS ↔ SQL (1500 prípadov) | 0 rozdielov |
| `formulas.test.ts` / `StaffView.test.tsx` | 53 / 45 PASS |
| akademické a ostatné SQL testy (facility 85, foundation 102, training 42, races 77, departure 49, founding 57, market, sponsors, league, rider_contracts/swaps/development …) | PASS |
| TS testy celkom | 77 z 78 OK (padá `sponsors/catalog.test.ts`, existovalo už pred personálom) |
| typecheck, `i18n:check` (1109 kľúčov), engine 139/139, `next build` | OK |

### Testy, ktoré padajú aj BEZ personálu (overené na základe bez migrácií 07/08)
- `rider_state` (závisí od aktuálneho dátumu/času), `sponsors_fixes` (2 zlyhania), `s1o5_revert_procedure` (1 zlyhanie, `radar.test.ts`, `catalog.test.ts`), `sponsors/catalog.test.ts`. Nesúvisia s personálom; neopravoval som ich (mimo rozsahu).

## Zistenia a predpoklady na potvrdenie
1. V repozitári neexistuje job na koniec sezóny (postup/zostup). Zmena ligy sa aplikuje v okamihu zmeny `profiles.league`; budúci job musí volať `staff_apply_league_change(manažér, liga, herný_dátum)`.
2. Vek klubu sa pre staršie účty počíta od začiatku herného kalendára (nie od skoršieho založenia účtu).
3. Ponuky sa náhodne generujú server-side raz a ukladajú (nie z HMAC semienka); sú nemenné.
4. Personál závisí od tabuliek mien akadémie (rollback 08 → 07 PRED rollbackom akadémie).
5. Všetky čísla (základný plat 100 €, distribúcia, pásma) sú BALANCE_PLACEHOLDER.
6. Screenshoty sú z ukážkových dát bez databázy (červený pruh „Termíny sa nedajú overiť“ je len preto).

## Neoverené
Nič nebolo spustené na reálnom Supabase ani Vercel; súbežnosť a deadlocky sú overené len na lokálnom Postgrese 16.
