> **Poznámka 2026-11-30:** odhaľovanie skupín atribútov je podľa skutočných dní v akadémii (70/140/210), nie podľa herných týždňov; tréning a doťahovanie podľa `AKADEMIA_IMPLEMENTACIA_REPORT.md`.

# Mládežnícka akadémia — implementačný plán a Etapa 0 (kontrola stavu)

**Dátum:** 30. 11. 2026 · **Stav:** iba analýza a návrh. Žiadna zmena kódu, migrácia ani nasadenie. Základ: `origin/main` commit `5c3c05f` (od poslednej kontroly bez nových commitov).
Overenie platí pre zdrojový kód v repozitári. **Stav produkčnej databázy som nemohol overiť** (napr. či je migrácia `20261122_06` spustená).

## 1. Čo som skontroloval
`supabase/schema.sql` a všetkých 24 migrácií, `lib/facilities/*`, `lib/leagues.ts`, tréningové SQL funkcie, kalendár (`tour_schedule`, `game_week_*`, `sponsor_week_key`), zmluvy, starnutie, trh, `riders` a ich práva, vzor generovania jazdca, existujúce SQL testy a i18n.

## 2. Zistenia (fakty z kódu)
| # | Zistenie | Dôsledok |
|---|---|---|
| Z1 | `player_facilities`: 5 stĺpcov úrovní s `CHECK between 1 and 5`; `upgrade_facility()` má natvrdo ligové stropy 1/2/3/4/5, `v_current >= 5` a pravidlo „ostatné budovy najviac Team Center + 1". | Treba nové CHECK, nové stropy, novú RPC. |
| Z2 | TS: `FacilityLevel = 1..5` a `Record<FacilityLevel, …>` v 19 súboroch (`config.ts`, `capMath.ts`, `leagues.ts`, UI, testy). Ceny `FACILITY_UPGRADE_PRICE` sú len pre 1–5 (BALANCE_PLACEHOLDER). | Zmena typu zasiahne ~19 súborov. |
| Z3 | Účinky budov sú natvrdo v SQL: tréningové centrum odomyká vekové pásma pri úrovniach 2/3/4/5, regenerácia 1–5, Technické centrum 1–5, kapacity Team Center 1–5, skauting 1–5. Aktuálne telo je v `20261119_04` (a staršie verzie v 3 ďalších migráciách) a zrkadlí TS. | Po ×3 by sa účinky bez mapovania zmenili (všetko odomknuté už na úrovni 3). |
| Z4 | Rookie má dnes strop 1 (bez vylepšovania), nové zadanie 3. Všetci existujúci manažéri majú dnes aspoň L1 (riadok sa vytvorí pre každý profil), po ×3 teda 3. Noví majú začať na 1. | Nekonzistencia „starý L1 → 3" vs. „nový manažér 1". |
| Z5 | Vylepšenie budov dnes neúčtuje peniaze (cenník je „provizórny", ledger neexistuje). | Nové vyššie úrovne by boli zadarmo. |
| Z6 | Tri rôzne „týždne": herný týždeň = pondelok 00:00 UTC (`game_week_index`), sezóna = 10 týždňov od 17. 8. 2026; sponzorský týždeň = nedeľa 00:00 Europe/Bratislava (`sponsor_week_key`). Príchod kandidáta (nedeľa) teda predchádza zmene herného týždňa o ~25–26 h. | Treba presne definovať, čo je „týždeň pobytu" (návrh nižšie). |
| Z7 | Plánovač **neexistuje**. Všetko beží „lazy" pri akcii hráča (`process_my_due_training`, `process_season_aging`, plnenie sponzorov). História úrovní budov a líg sa neukladá (len súčasné hodnoty; `rider_acquisitions` má snímku ligy). | Neaktívny manažér dostane tréning až pri ďalšom prihlásení; presné historické úrovne nie sú k dispozícii. |
| Z8 | `process_season_aging()` starí iba `riders` a `market_riders` (podľa `created_at < začiatok ďalšej sezóny`). Nové tabuľky ignoruje. | Akadémia musí byť zapojená do toho istého prechodu v tej istej transakcii. |
| Z9 | `riders.player_id` je UNIQUE, `tour_registrations.rider_id`, `training_plans.rider_id` a zmluvy majú FK na `riders`. | Potvrdené: juniori musia byť v samostatných tabuľkách (`academy_*`). |
| Z10 | `riders` majú stĺpcové práva (SELECT iba na viditeľné stĺpce), trh má skryté stĺpce a odhady cez `my_rider_estimates()`. | Vzor pre skryté hodnoty juniorov existuje a použije sa. |
| Z11 | Generovanie jazdca je v TS (`initialMarket.ts`). Existujúci `create_my_starter_rider(p_rider jsonb)` berie hotový JSON od klienta. Projekt nepoužíva service-role kľúč. | **Tento vzor je pre akadémiu nebezpečný**: hráč by mohol RPC zavolať s vlastným 5★ jazdcom. Viď O-A2. |
| Z12 | Zmluvy: trvanie vždy 10 týždňov, platnosť je odvodená, stav `ended` je vyhradený, **obnova ani predĺženie neexistujú**, vypršanie nemá následok. | Automatická výmena hlavného jazdca nie je možná. Len dátový model a rozhranie. |
| Z13 | **OPRAVENÉ (2026-11-30):** repozitár má Kalendár V2 – Tour v týždňoch 2, 4, 6, 8, 10 (`activate_game_calendar_v2()`); pôvodný údaj 2, 5, 5, 7, 9 pochádzal zo zastaraného `schema.sql`. Produkčný stav neoverený (`select public.game_calendar_info();`). | Simulácia sa zopakuje s Tour 2/4/6/8/10 v etape 8. |
| Z14 | Systém trénerov neexistuje (len stránka Staff a kapacity Team Center). | Tréner = rozhranie s predvolenou hodnotou. |
| Z15 | Trh (`market_riders`) nemá pôvod, dôvod umiestnenia ani pôvodného manažéra; `source` je len `admin`/`week6`. Pripravená, ale nevolaná funkcia `purge_unsold_young_market_riders()` by mohla ukončiť kariéru absolventov. Cenu trh nemá. | Etapa 7, mimo etáp 1–4. |
| Z16 | Feature flag vzor existuje (`development_model_settings` + `development_model_enabled()`). | Rovnaký vzor pre `academy_enabled()`, predvolene vypnuté. |

## 3. Navrhované riešenia (na schválenie)
**Mapovanie účinkov (O-A1):** jedna funkcia `legacy_effect_level(l) = max(1, floor(l / 3))` v SQL aj TS. Všetky existujúce účinky budov (tréningové centrum, regenerácia, skauting, technické centrum, kapacity) sa čítajú cez ňu. Pri migrovaných hodnotách 3/6/9/12/15 sú účinky **presne ako dnes**; medzistupne (4, 5, 7, …) zostanú na nižšom kroku. Nič sa nenásobí. Definitívne bonusy budú v samostatnom návrhu zázemia.

**Migrácia ×3 (bezpečná, idempotentná):** hodnoty samy nepovedia, či už bola prenásobená (3 môže byť stará aj nová). Preto jednoriadková tabuľka `facility_scale_migration` a jedna transakcia: ak značka chýba → rozšíriť CHECK na 1–15, vynásobiť ×3, vložiť značku. Druhé spustenie nič nezmení. Pred spustením záloha tabuľky (`create table … as select`) a rollback skript. Poradie: najprv bezpečná časť A (funkcie, mapovanie, nové CHECK ako nadmnožina), potom nasadenie kódu, potom časť B (×3); alebo B tesne pred nasadením kódu — vyberie majiteľ (riziko R1).

**Ligové stropy 3/6/9/12/15:** zdroj pravdy `maxFacilityLevel()` v TS a zrkadlo v SQL (rovnaká konvencia „drž ručne v súlade", plus test parity).

**Čas:** kandidát sa generuje podľa `sponsor_week_key` (kľúč = dátum nedele). Tréning a „týždeň pobytu" podľa `game_week_index` (týždne úplne odpracované od prijatia: `game_week_index(teraz) − game_week_index(prijatý)`; odhalenie presne pri 10/20/30). Letný čas rieši `Europe/Bratislava`; herné týždne sú v UTC bez posunu. Zameškané udalosti sa spracujú v chronologickom poradí s idempotentným kľúčom (junior, herný týždeň). Pri chýbajúcej histórii sa použije **súčasná** účinná úroveň a liga (rovnako ako pri hlavnom jazdcovi) a to sa zdokumentuje.

**Dátový model (Etapa 2–3, návrh):** `academy_settings` (manažér, typ, vybudovaná úroveň; 1 riadok), `academy_riders` (verejné polia + stav + čas prijatia), `academy_rider_hidden` (potenciál, tréningové a skryté vlastnosti, aptitude; **bez klientskych práv**), `academy_offers` (1 ponuka na manažéra a týždeň: UNIQUE(manager, week_key), platnosť 7 dní), `academy_training_log` (UNIQUE(junior, herný týždeň)), `academy_ovr_history`, neskôr `academy_race_*`, `academy_successor` (UNIQUE na manažéra), `academy_events` (idempotentný záznam udalostí). Kapacita 3 sa vynúti v transakcii s `FOR UPDATE` zámkom na `academy_settings`, nie len v aplikácii. Všetky mutácie cez `security definer` RPC s `auth.uid()`, RLS iba SELECT vlastných verejných polí.

**Zdieľané jadro tréningu:** SQL pomocné funkcie V2 (`dev_efficiency`, `dev_plan_*`, `dev_phys_room`, `dev_attribute_gap`) sa znovu použijú v novej `academy_train_week()`; mení sa iba rozpočet týždňa: ×(1 + bonus akadémie) × koeficient trénera, kapacita 75 %, bez bonusu tréningového centra, pripravenosť fixne 100 (predpoklad simulácie, treba potvrdiť). TS zrkadlo (`core.ts`) a test parity SQL↔TS podľa existujúceho vzoru.

## 4. Otvorené rozhodnutia — potrebujem odpoveď pred Etapou 1/2
| ID | Otázka | Odporúčanie |
|---|---|---|
| **O-A1** | Mapovanie existujúcich účinkov na 1–15 (viď kap. 3). | `max(1, floor(l/3))`. |
| **O-A2** | Ako generovať kandidáta bezpečne? (a) v SQL (`plpgsql` + `gen_random_bytes`; port generátora + test parity), alebo (b) TS generátor + service-role kľúč iba na serveri (nový secret na Vercel, RPC dostupné len pre service_role), alebo (c) TS generuje a RPC len kontroluje rozsahy (**nebezpečné**, hráč môže poslať vlastného 5★). | (a), ak nechceš service-role kľúč; (b) je jednoduchší a znovu použije generátor. Nie (c). |
| **O-A3** | Pravidlo „ostatné budovy najviac Team Center + 1" na stupnici 1–15: +3 (rovnocenné), +1, alebo bez pravidla. | +3 (zachová dnešné správanie). |
| **O-A4** | Existujúci L1 → 3 (podľa zadania), kým noví začínajú na 1. Ponechať doslovne? Ďalej: Rookie môže teraz vylepšovať do 3 (dnes vôbec). | Doslovne ×3; Rookie do 3 podľa zadania. |
| **O-A5** | Vylepšenia nad dnešné úrovne sú bez cien (Z5). Zamknúť upgrade nových úrovní za feature flag, kým nebude ekonomika? | Áno, vylepšovanie nad migrovaný stav zamknúť flagom. |
| **O-A6** | Môže junior štartovať v oboch Tour v týždni 5 (`danube`, `coastal`)? Určuje, či sú max. 5 Tour × +2 = 10 skúseností reálne. | Rovnako ako hlavný jazdec (podľa pravidiel registrácie). |
| **O-A7** | Nástupca: zmluva vždy 10 týždňov a bez obnovy → prípad „20/24-ročný nástupca čaká na koniec zmluvy" je v praxi nejasný. Nechať iba dátový model + rozhranie bez aktivácie (podľa zadania)? | Áno, bez aktivácie; rozhodnutie o dĺžke zmlúv samostatne. |
| **O-A8** | Koeficient trénera v produkcii, kým personál neexistuje. | 1,00 (priemerný), konfigurovateľné. |
| **O-A9** | Pripravenosť juniora fixne 100 (bez energie/únavy), ako v simulácii. | Áno. |

## 5. Etapy a plán súborov
| Etapa | Obsah | Hlavné súbory (návrh) | Testy |
|---|---|---|---|
| 0 | tento audit | `docs/AKADEMIA_*` | — |
| 1 Zázemie | stupnica 1–15, ×3 migrácia, stropy, účinná úroveň, `legacy_effect_level`, budova „akadémia" | 1 migrácia A + 1 migrácia B + rollback; `facilities/config.ts`, `capMath.ts`, `leagues.ts`, `repository.ts`, `actions.ts`, UI facilities, 7× i18n, `schema.sql` | SQL parita účinkov pred/po, idempotencia ×3, stropy, typecheck, i18n:check |
| 2 Základ | tabuľky, RLS, flag, ponuky, kapacita, prijatie/prepustenie, generovanie (podľa O-A2) | migrácia, `lib/academy/*`, server actions | 4. junior, duplicitná ponuka, súbežnosť, hidden |
| 3 Tréning | `academy_train_week`, bonusy, OVR história, odhaľovanie 10/20/30, chronologické dobehnutie | migrácia, `lib/academy/*` | parita SQL↔TS, opakovaný tréning, replay |
| 4 UI | hlavná obrazovka, karta juniora, kandidáti, akcie, preklady | `app/academy/*`, `components/academy/*`, 7× i18n | responzivita, i18n, build |
| 5–8 | po schválení etapy 4 | — | — |

Podľa pravidla projektu (zmena viac než jedného súboru) **nezačínam Etapu 1 bez tvojho schválenia tohto plánu a odpovedí O-A1…O-A9.**

## 6. Ochrana pred rizikami (čo sa overí testami)
4. junior, dvaja nástupcovia (UNIQUE), opakované generovanie (UNIQUE manažér+týždeň), opakovaný tréning a skúsenosti (UNIQUE junior+týždeň / junior+Tour), dvojitý predaj (zámok + stav), skryté atribúty (stĺpcové práva, žiadny SELECT na `academy_rider_hidden`), manipulácia s OVR/potenciálom (klient nemá INSERT/UPDATE), súbežnosť (`FOR UPDATE`, advisory lock), neoprávnené povýšenie (iba cez RPC s kontrolou).

## 7. Riziká nasadenia
- **R1** Nesúlad poradia kód ↔ migrácia ×3 (starý kód by čítal 3 ako starú L3). Riešenie: okno nasadenia alebo dvojfázová migrácia.
- **R2** Natvrdo zapísané úrovne v 4 verziách SQL funkcií: nová migrácia musí prepísať aktuálnu verziu (`create or replace` neprepíše staršie telo iného podpisu; overiť v `pg_proc`).
- **R3** Lazy processing: neaktívny manažér dobehne tréning až pri návrate (limit spätného dobehnutia sa určí v Etape 3).
- **R4** Simulácia používala 3 Tour; po 5 Tour môže byť vplyv skúseností na OVR iný.

## 8. Zatiaľ nie je overené
Stav produkčnej databázy; skutočný stav `pg_proc` (ktorá verzia funkcie je živá); celá typová kontrola aplikácie a produkčný build (spustím v Etape 1).
