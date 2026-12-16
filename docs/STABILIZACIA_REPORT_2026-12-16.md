# Stabilizačný report – Cycling Manager (2026-12-16)

Vetva `feature/personal-v1` nad `origin/main` (`0cafb87`). Nič nie je pushnuté ani nasadené. Personál, akadémia a ostatné vypínače ostávajú VYP.

## 1. Zmeny
| Oblasť | Zmena |
|---|---|
| Personál V1 | začlenený (migrácie `20261202_07`, `_08`, stránka `/staff`, i18n 7 jazykov), vypínač `staff_settings.enabled` VYP, nezávislý od akadémie |
| Vek klubu | oprava: počíta sa zo skutočnej registrácie bez orezania na 2026-08-17 (`staff_club_full_weeks`), 10 nových testov; detail `docs/personal/PERSONAL_VEK_KLUBU.md` |
| Sponzori | odstránená osirotená `SponsorCatalog.tsx` + jej test; `catalog.test.ts` nezmenený a prechádza |
| Testy | pevný testovací čas (libfaketime, iba testovací Postgres) pre 14 SQL skriptov; `sponsors_fixes` dátumovo nezávislý; flake v `staff.test.sh` opravený |
| Diagnostika | `supabase/diagnostics/PRODUKCIA_DIAGNOSTIKA_LEN_CITANIE.sql`: len čítanie, rozlišuje [POTVRDENÉ históriou] a [ODHAD z objektov], vek klubov (agregáty) |
| Upratanie | odstránené omylom pridané `.whl` balíky |

## 2. Testy (čerstvý export z commitu, `npm ci`)
| Kontrola | Výsledok |
|---|---|
| typecheck | OK |
| `engine:test` | 139/139 |
| `i18n:check` | 7 jazykov × 1109 kľúčov |
| web TS testy | 77/77 súborov |
| SQL (29 skriptov vrátane personálu, akadémie, sponzorov) | všetky exit 0, 0 FAIL |
| `staff.test.sh` | 211/0 (vrátane rollbacku a paritných testov) |
| `s1o5_revert_procedure` (rollback, ako root na kópii) | 16/0 |
| produkčný build | v sandboxe padá iba na Google Fonts (sieť); na kópii bez `next/font/google` prešiel (všetky trasy vrátane `/staff`, `/sponsors`); v repozitári nič nezmenené |
| nezávislosť od reálneho dátumu | SQL balík bol celý spustený pri reálnych hodinách posunutých na 2027-03-10 a 2028-02-20 (všetko zelené po oprave piatich skriptov) a na 2026-10-05 (28 z 29; zvyšný `training_plans_calendar` bol následne opravený a overený samostatne bez posunu, 4× 109/0; jeho overenie s vonkajším posunom je v sandboxe nespoľahlivé kvôli dvojitému načítaniu libfaketime). Finálny celý beh bez posunu: 29/29. TS aj engine pri 2028-02-20 zelené |

### Dátumovo závislé testy
Posun reálnych hodín odhalil, že popri `academy_departure`, `academy_races` a `sponsors_fixes` (opravené skôr) by sa po prechode kalendára do ďalšej sezóny (začiatok 2027-01) pokazilo ďalších päť skriptov (`development_v2`, `rider_swaps`, `rider_swaps_state`, `training_security`, `staff`) a pri posune do minulosti ešte sedem (`academy_training`, `league_divisions`, `market_reset_safety`, `rider_contracts`, `rider_state`, `sponsors_generator`, `training_plans_calendar`). Oprava je rovnaká: testovací Postgres beží pod libfaketime s pevným začiatkom `2026-12-02 12:00` (`supabase/tests/fixed_clock.sh`), spolu 14 skriptov (`training_plans_calendar` má hodiny pinnuté aj pre klientske procesy, `fixed_clock_export`). Scenáre, pravidlá ani očakávané hodnoty sa nemenili. Zvyšných 15 skriptov prešlo pri všetkých troch posunoch bez zmeny.

**Pevný čas ovplyvňuje iba testy:** `LD_PRELOAD` sa nastaví výhradne príkazom štartu throw-away Postgresu v `fixed_clock_start`. V `apps/`, `packages/`, `supabase/migrations/`, `schema.sql` sa nevyskytuje `faketime`, `LD_PRELOAD` ani `fixed_clock`; herný čas v produkcii je skutočný `now()`.

## 3. Čo som v spore s predošlým reportom opravil
- „Vek klubu sa u starších účtov počíta od začiatku kalendára“ bola **chyba**, nie vlastnosť (opravená, pozri vyššie). Nikdy neposkytovala lepší personál, len horší pre účty pred 2026-08-17.
- `/settings` nie je hotové (prázdna kostra), opravené v Biblii.

## 4. Otvorené
1. **Spustiť diagnostiku v produkcii** a poslať výstup. Až podľa neho sa označí, čo je nasadené. Skript hlási aj dôveryhodnosť `profiles.created_at`.
2. Ak diagnostika ukáže, že `created_at` starších účtov nie je skutočná registrácia, navrhnutá je ručná oprava z `auth.users.created_at` po schválení (nie automatický vek celej hry).
3. Mriežka „dokončeného týždňa“ (klub v strede týždňa začína počítať od pondelka): bez zmeny, rozhodnutie je tvoje.
4. Ak bola migrácia `20261202_07` už spustená na testovacom projekte, treba ju spustiť znova (idempotentná).

## 5. Dodatok (po produkčnej diagnostike)
- Finálny kompletný beh SQL balíka na čerstvom exporte posledného commitu (po poslednej úprave `training_plans_calendar`): **30 z 30 skriptov exit 0, 0 FAIL** (29 pôvodných + nová `upgrade_rehearsal.test.sh` 44/0). `staff` 211/0, `training_plans_calendar` 109/0.
- Plán nasadenia ôsmich migrácií: `docs/NASADENIE_8_MIGRACII_PLAN.md`.

## Doplnok 2026-12-16 (príprava kroku A)
- Celý SQL balík bol zopakovaný na PostgreSQL 17.12 (zhodná s produkciou): 30 skriptov, 0 FAIL; `upgrade_rehearsal` 71/0 na PG16 aj PG17.12.
- Jediné zlyhanie na PG17 (`sponsors_generator`, check „10 aj 20 týždňov“) bolo nestabilným testom (náhodné UUID hráča), nie chybou hry; test je opravený, ďalšie 4 behy 91/0.
- Produkčný web = `02fd668`; počet nových triggerov = 7.
