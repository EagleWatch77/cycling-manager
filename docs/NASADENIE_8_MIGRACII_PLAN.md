# Plán bezpečného nasadenia ôsmich migrácií (2026-12-16)

**Nič z tohto nie je vykonané.** Schválená je iba príprava kroku A (kontrola prostredia a záloha, `docs/KROK_A_POSTUP.md`). Produkčné migrácie, push do `main` a zapnutie čohokoľvek schválené NIE sú. Akadémia a personál ostávajú po všetkých krokoch VYP; tri živé systémy (Tréning V2, Stav jazdca, Kalendár V2) sa nemenia.

Migrácie (v tomto poradí): `20261130_01_facility_scale_15`, `_02_academy_foundation`, `_03_academy_training`, `_04_academy_junior_races`, `_05_academy_departure`, `20261201_06_academy_founding`, `20261202_07_staff_foundation`, `20261202_08_staff_league_hook`.

## 1. Východisko (produkčná diagnostika 2026-12-16: 59 OK, 26 WARN, 0 FAIL)
Presný rozpis 26 WARN (podľa majiteľa):
| WARN | Počet | Význam |
|---|---|---|
| chýba `supabase_migrations.schema_migrations` | 1 | história migrácií neexistuje (migrácie sa púšťali ručne) |
| nenasadené migrácie (akadémia, zázemie, personál) | 8 | cieľ tohto plánu |
| chýbajú nastavenia `academy_settings.enabled`, `staff_settings.enabled`, `facility_settings.upgrades_enabled` | 3 | vzniknú migráciami (všetky VYP) |
| Tréning V2, Stav jazdca, Kalendár V2 sú ZAP, diagnostika čakala VYP | 3 | **zámerne, ostáva ZAP**; očakávanie v diagnostike je opravené na ZAP (po oprave by bolo 23 WARN) |
| chýbajúce tabuľky akadémie (`academy_manager_state`, `academy_riders`, `academy_offers`, `academy_training_log`, `academy_tour_entries`, `academy_tour_stage_scores`) | 6 | vzniknú migráciami |
| chýbajúce tabuľky personálu (`staff_members` ×2 kontroly, `staff_offers`, `staff_events`) | 4 | vzniknú migráciami |
| chýbajúca funkcia `staff_bonus` | 1 | vznikne migráciou |

Ostatné fakty: PostgreSQL **17.12**; 24 starších migrácií a sponzori `20261122_01`–`_06` majú očakávané objekty (odhad z objektov, nie z histórie); ekonomika sponzorov, nákup a výmena jazdcov VYP; 1 účet (najstarší z 2026-09-04, žiadny pred štartom kalendára 2026-08-17, žiadny s budúcim dátumom); 100 dostupných jazdcov, 6 ponúk sponzorov, 0 výsledkov pretekov; všetky existujúce tabuľky v `public` majú zapnuté RLS.

**Produkčný web = commit `02fd668`** (overené cez GitHub Deployments: stav `success`, 2026-12-16 11:07). Je to **nový web** (obsahuje akadémiu aj personál, oboje skryté). Takže už dnes beží nový web nad starou databázou (Zázemie ukazuje úrovne 1–5 na stupnici 1–15; bez pádu). Vo Verceli to musíš ešte potvrdiť očami (krok A1), ja Vercel nevidím.

## 2. Čo migrácie robia s existujúcimi objektmi
Všetko ostatné sú nové tabuľky a funkcie (`academy_*`, `staff_*`, `facility_*`), ktoré nikto nevolá, kým je vypínač VYP.

| Migrácia | Zásah do existujúceho |
|---|---|
| `20261130_01` | **jediný zásah do živých dát:** `player_facilities`: úrovne ×3 práve raz (1→3, 2→6, 3→9, 4→12, 5→15; značka `facility_scale_migration` bráni druhému násobeniu), nový stĺpec `academy_level`, CHECK 1–5 sa nahradí 1–15. Funkcia `upgrade_facility` sa nahradí (vylepšovanie je zablokované, kým nie je ekonomika; admin nie). Dve živé tréningové funkcie `apply_development_plan_v2` a `apply_training_plan_internal` sa **opravia na mieste presným textom** (ak sa text nezhoduje, migrácia zlyhá a nič sa nezmení). Účinok budov sa nemení: efekt = úroveň/3, takže každá budova robí presne to, čo predtým. |
| `_02` | nové tabuľky a mená, nič existujúce |
| `_03` | trigger `academy_profiles_league_guard` na `profiles` (pred zmenou ligy); hook `process_manager_events_before_change` (dovtedy prázdny) |
| `_04` | triggery na `tour_registrations` (po vložení, pred zmazaním); pri VYP akadémii nič nerobia |
| `_05`, `_06` | iba nové objekty akadémie |
| `_07` | iba nové objekty personálu |
| `_08` | trigger `staff_profiles_league_after` na `profiles` (po zmene ligy) |

### Nové triggery (presný počet: 7)
Skoršia správa písala „tri“ a zároveň „dva na profiles a dva na tour_registrations“; správne je **7 spolu, 4 na existujúcich tabuľkách**:
| # | Trigger | Tabuľka | Účel | Pri akadémii a personáli VYP |
|---|---|---|---|---|
| 1 | `academy_profiles_league_guard` (BEFORE UPDATE OF league) | `profiles` (existujúca) | pri zmene ligy najprv spracuje splatný tréning akadémie; pri chybe zmenu ligy zablokuje (fail-closed) | nerozlišuje vypínač; bez riadkov akadémie nič nerobí (zoberie advisory zámok, nič nezapíše) |
| 2 | `staff_profiles_league_after` (AFTER UPDATE OF league) | `profiles` (existujúca) | po zmene ligy upraví personál, ponúkne nových ľudí | ponuky vznikajú len keď `staff_enabled()`; VYP = nič |
| 3 | `academy_registration_snapshot` (AFTER INSERT) | `tour_registrations` (existujúca) | uloží stav akademikov pri registrácii na Tour; chyby len varovanie, registráciu nezastaví | bez aktívnych akademikov skončí hneď |
| 4 | `academy_registration_delete_guard` (BEFORE DELETE) | `tour_registrations` (existujúca) | pri odhlásení spracuje splatný tréning a zruší čakajúce záznamy akadémie | bez aktívnych akademikov nič |
| 5 | `academy_junior_left_cancel_entries` | `academy_riders` (nová) | zruší čakajúce prihlášky odídeného junior jazdca | tabuľka prázdna |
| 6 | `staff_members_guard` | `staff_members` (nová) | strážca zmien riadkov personálu | tabuľka prázdna |
| 7 | `staff_offers_guard` | `staff_offers` (nová) | strážca zmien ponúk personálu | tabuľka prázdna |

Správanie s VYP je pokryté skúškou upgradu (kap. 3): registrácia a odhlásenie z Tour, zmena ligy tam a späť, aj pre manažéra **bez** riadku v `player_facilities`; nevznikol žiadny riadok `academy_*` ani `staff_*`.

## 3. Čo je dokázané (lokálne, skutočný Postgres)
- **Skúška upgradu** `supabase/tests/upgrade_rehearsal.test.sh` (**71/0 na PostgreSQL 16 aj 17.12**): databáza ako produkcia (schéma + 24 migrácií, Tréning V2, Stav jazdca, Kalendár V2 ZAP, manažér s jazdcami, plánom a ponukami sponzorov) → 8 migrácií po jednej; **po každej** migrácii test funkčnosti (kalendár, RPC, registrácia/odhlásenie z Tour, zmena ligy tam a späť). Po všetkých 8: každá doterajšia tabuľka bajt po bajte rovnaká okrem `player_facilities`; vypínače nezmenené (akadémia, personál, vylepšovanie VYP); webové volania fungujú; druhý beh nič nemení; manažér bez riadku zázemia funguje.
- **Úplný návrat databázy** (rollbacky 08 → 07 → 06 → 05 → 04 → 03 → 02 → 01): tabuľky identické s pôvodnými, úrovne zázemia späť na pôvodné, pôvodný text tréningových funkcií, starý systém funguje, tri živé vypínače ZAP. Test overený mutáciou (vynechanie rollbacku zázemia test zhodí).
- `facility_scale_15.test.sh` (85/0): rovnakí jazdci pred (L) a po (3L) majú identický výsledok pre obe tréningové cesty.
- **Celý SQL balík na PostgreSQL 17.12: 30 skriptov, všetky 0 FAIL** (po úprave jedného nestabilného testu, pozri nižšie). Na PostgreSQL 16: 30/30.
- Poznámka k testu `sponsors_generator`: raz na PG17 zlyhal check „v ponukách elite sa objavia 10 aj 20 týždňov“. Príčina: dĺžka je pseudonáhodná funkcia náhodného UUID hráča, test generoval fixných 8 sád. Nie je to chyba hry ani verzie PG. Test teraz generuje sady, kým sa objavia obe dĺžky (max. 40); 3 + 1 beh na PG17 91/0.
- **Kompatibilita so Supabase (statická kontrola 8 migrácií):** žiadne `create extension`, `pg_cron`, `service_role`, `storage`, `vault`, `supabase_admin`; používajú sa len `auth.uid()` a odkazy/selecty na `auth.users`, `gen_random_uuid()`. Všetko je štandardné pre PG 15–17.
- **Čo lokálne nie je dokázané:** reálne správanie Supabase (SQL Editor, pooler, platformové roly). To dokazuje až testovací Supabase projekt (krok B).

## 4. Kompatibilita webu s databázou
Web číta chýbajúce funkcie ako „vypnuté“ (`academy_enabled`, `academy_my_state`, `staff_my_state`, `facility_upgrades_enabled` pri chybe = vypnuté), takže **nový web nad starou databázou nepadá**. Opačne to neplatí:

| Web \ DB | Stará DB (úrovne 1–5) | Migrovaná DB (úrovne 3–15) |
|---|---|---|
| **Starý web** (`5c3c05f` a staršie) | funguje | **POZOR:** tabuľky podľa úrovne (`RECOVERY_MULTIPLIER[level]`, `TECHNICAL_RISK_REDUCTION[level]`) vrátia pri úrovni 6–15 `undefined`: nesprávne zobrazenie na stránkach Zázemie, Bicykel, Dashboard. Údaje v DB sú v poriadku, tréning sa počíta v DB správne |
| **Nový web** (`02fd668` = dnešná produkcia; `0cafb87` a novší) | funguje; Zázemie ukazuje úrovne 1–5 na stupnici 1–15 (zavádzajúce, bez pádu), akadémia a personál skryté | funguje, všetko konzistentné |

Z toho plynie: **produkčný web je už nový (`02fd668`), takže pred databázou netreba nasadzovať web.** Podmienka: v kroku A1 si overíš vo Verceli, že Production = `02fd668` (alebo novší). Ak by tam bol starší commit, stop a ozvi sa.

Pre jednotlivé fázy:
- **Pred migráciami:** nový web, stará DB: bez pádu. Zázemie zavádzajúce (úrovne 1–5 z 15); nemeň budovy (vylepšovanie je v novom webe aj tak zablokované).
- **Počas migrácií** (cca 2–5 minút): `_01` je jedna transakcia, takže zmena stupnice je atomická (zákazník vidí buď starú, alebo novú). Nehraj počas okna.
- **Po migráciách:** nový web + nová DB = konzistentné, Zázemie ukazuje 3/6/9/12/15 podľa ligy, akadémia a personál skryté (vypínače VYP).

## 5. Plán

### A. Pred čímkoľvek (len čítanie, nič nemeníš) – jednoduchý postup je v `docs/KROK_A_POSTUP.md`
A1 Vercel: Production = `02fd668`. A2 Úplná záloha + overenie + skúšobná obnova (nižšie). A3 Diagnostiky (3 súbory, 0 FAIL). A4 Otlačok tabuliek „pred“. A5 Potvrdenie, že testovací Supabase projekt je samostatný (nižšie). A6 Nikto nehrá.

#### Záloha a overenie, že sa dá obnoviť
- Supabase Free nemá automatické zálohy ani tlačidlo Restore. Používa sa balík `tool/supabase-backup` (`zaloha-supabase-windows`): `01_zaloha` (pg_dump), `02_over_zalohu` (kontrolné súčty, každý riadok každej tabuľky v `public`, `auth`, `storage` porovnaný hashom proti databáze, sekvencie), `03_skusobna_obnova` (obnova do **lokálneho** Postgresu, nikdy do Supabase).
- **Nástroje musia byť PostgreSQL 17 alebo novšie** (server je 17.12; skript sa pri staršom `pg_dump` zastaví). Lokálny PostgreSQL pre krok 03 tiež 17+.
- Balík bol overený len na Linuxe (PowerShell 7) proti falošnej DB, **nie na Windows 11 a nie so skutočným Supabase**: preto prvý beh opatrne, výsledok „ÚPLNÁ A OVERENÁ“ aj „ÚPLNÁ ZHODA“ sa očakáva; pri inom výsledku pošli text z okna (bez hesiel) a migrácie sa nezačnú.
- Záloha sa nedá obnoviť do produkcie skriptom (zámerne). Neobsahuje Storage súbory, Vault, Edge Functions, nastavenia Auth ani roly.
- Doplnok: `02_ZALOHA_KLUCOVYCH_TABULIEK_LEN_CITANIE.sql` (JSON kľúčových tabuliek; dáta ostávajú mimo Gitu).

#### Otlačok tabuliek a bežná hra
`01_OTISK_TABULIEK_LEN_CITANIE.sql` vypíše pre každú tabuľku počet riadkov a md5 a zaradí ju: `NESMIE_SA_ZMENIT` (nastavenia, katalógy, trh, výsledky…), `LEN_PRI_HRE` (tabuľky, ktoré web mení pri návšteve: spracovanie tréningu a stavu, ponuky sponzorov, registrácie, ligy), `MIGRACIA_X3` (`player_facilities`), `NOVA_TABULKA`. Hra nemá cron, takže **bez návštevy webu sa dáta nemenia**. Preto: oba otlačky (pred prvou a po poslednej migrácii) urob bez otvárania aplikácie. Zmena v `LEN_PRI_HRE` sama o sebe nie je chyba, ak si medzitým hral; zmena v `NESMIE_SA_ZMENIT` je alarm.

### B. Testovací Supabase projekt (nový, bez ostrých dát)
**Samostatnosť (kontrolný zoznam, urob ako prvé):** (a) iný projekt, iný „project ref“ a iná URL ako produkcia; (b) jeho kľúče (`NEXT_PUBLIC_SUPABASE_URL`, `NEXT_PUBLIC_SUPABASE_ANON_KEY`) sú iba v prostredí **Preview** vo Verceli alebo v lokálnom `.env.local`, nikdy nie v Production; (c) premenné Production vo Verceli sa nemenia a testovací web ich nepoužíva; (d) testovací web beží na preview adrese, nie na produkčnej doméne; (e) kľúče ani heslá nikdy do chatu ani do Gitu; (f) v testovacom projekte nie je skopírovaný žiadny produkčný záznam.
Účel: Supabase špecifiká a vizuálna kontrola webu so zapnutou akadémiou a personálom.
1. `STAGING_01a_zaklad_databazy.sql` (schéma + 8 najstarších migrácií), potom `STAGING_01b_migracie.sql` (ďalších 24 migrácií až po `20261202_08`; spolu 32).
2. Testovací web (Vercel preview alebo lokálne) na `feature/personal-v1`, premenné prostredia testovacieho projektu.
3. `STAGING_02` (akadémia ZAP, len test), `STAGING_04` (personál ZAP, len test), `STAGING_03` (účet do ligy). Prejdi postupy `docs/akademia/AKADEMIA_TESTOVACIE_NASADENIE.md` a `docs/personal/PERSONAL_NASADENIE.md`.
4. Spusti na testovacom projekte `PRODUKCIA_DIAGNOSTIKA_LEN_CITANIE.sql`: po `STAGING_02`/`_04` ukáže vypínače ZAP, to je správne len tu.
5. **Podmienka na pokračovanie:** žiadna chyba migrácie, web funguje, bez pádov v Zázemí a Dashboarde.
Poznámka: `STAGING_02` zapína Kalendár V2; v produkcii už je zapnutý, **STAGING súbory sa v produkcii nikdy nespúšťajú**.

### C. Produkcia (po tvojom výslovnom súhlase, jedno okno, bez hrania)
Každý súbor sa vloží **celý** do SQL Editora (každý je jedna transakcia; pri chybe sa vráti celý). Súbory sú v `supabase/migrations/`, nie `staging/`.
1. `20261130_01_facility_scale_15.sql` – skontroluj: bez chyby; `select training_level, recovery_level, team_center_level, academy_level from public.player_facilities;` (tvoje úrovne ×3, `academy_level` = 1) a `select count(*) from public.facility_scale_migration;` = 1.
2. `20261130_02_academy_foundation.sql`
3. `20261130_03_academy_training.sql`
4. `20261130_04_academy_junior_races.sql`
5. `20261130_05_academy_departure.sql`
6. `20261201_06_academy_founding.sql`
7. `20261202_07_staff_foundation.sql`
8. `20261202_08_staff_league_hook.sql`

**Pravidlá zastavenia:** pri akejkoľvek chybe **stop**, nepokračuj ďalším súborom, pošli mi presný text chyby. Migrácie sa pri chybe samé vrátia späť, takže nezostane polovičný stav. Rollbacky (len keby bolo treba): personál 08 → 07 (`supabase/diagnostics/staff/`), potom akadémia 06 → 05 → 04 → 03 → 02 → 01 (`supabase/diagnostics/academy/`); rollback `_01` je bezpečný, len kým si po migrácii nevylepšil budovu na stupnici 1–15 (inak sa odmietne).

### Bezpečný návrat (rollback) databázy aj webu, keď sa niečo pokazí medzi migráciami
Každá migrácia je jedna transakcia: pri chybe v súbore sa **sama celá vráti**, takže zlyhanie uprostred súboru nezanechá polovičný stav. Návrat je potrebný len vtedy, keď súbor prešiel, ale potom niečo nesedí (alebo sa po úspešnej sekvencii rozhodneš vrátiť). Návrat robíš **opačným poradím** a len po mojom pokyne; skripty sú v `supabase/diagnostics/academy/` a `supabase/diagnostics/staff/`.

| Skončil si po migrácii | Návrat databázy (v tomto poradí) | Stav webu |
|---|---|---|
| `_01` facility_scale_15 | `ROLLBACK_facility_scale_15.sql` (úrovne /3, CHECK 1–5, pôvodné tréningové funkcie; odmietne sa, ak sa medzitým vylepšovalo, čo je zablokované) | web ostáva `02fd668`; Zázemie opäť 1–5 (konzistentné s databázou) |
| `_02`–`_06` akadémia | `ROLLBACK_academy_founding` → `_departure` → `_junior_races` → `_training` → `_foundation`, potom `ROLLBACK_facility_scale_15` | web bez zmeny |
| `_07`, `_08` personál | `ROLLBACK_staff_league_hook` → `ROLLBACK_staff_foundation`, potom akadémia ako vyššie | web bez zmeny |

Dôkaz: úplný návrat všetkých 8 migrácií je v skúške upgradu (kap. 3): tabuľky identické, úrovne zázemia späť (2,2,1,1,2), pôvodný text funkcií, systém funguje, tri živé vypínače ZAP.

**Web:** nový web (`02fd668`) funguje nad starou aj novou databázou, preto sa web pri návrate databázy **nemení**. Ak by bolo treba vrátiť aj web: Vercel → Deployments → starší úspešný nasadenie → `…` → *Promote to Production* (Instant Rollback), alebo v GitHub Desktop *Revert* commitu + push. **Cieľ návratu webu musí byť `02fd668` alebo `0cafb87`/novší.** Web staršieho dátumu (`5c3c05f` a pred akadémiou) sa nikdy nenasadzuje nad migrovanú databázu (zlé zobrazenia Zázemia, Bicykla, Dashboardu); je bezpečný len spolu s úplným návratom databázy.
Zálohu (krok A) **neobnovuješ do produkcie sám**: obnova zo zálohy je krajné riešenie a robí sa spolu so mnou.

### D. Overenie po migráciách (len čítanie)
1. `PRODUKCIA_DIAGNOSTIKA_LEN_CITANIE.sql`: všetkých 32 migrácií „objekty nájdené“, **0 FAIL**; vypínače: Tréning V2, Stav jazdca, Kalendár V2 = ZAP (nezmenené), akadémia a personál = VYP, sponzorská ekonomika a výmeny = VYP, vylepšovanie zázemia = VYP.
2. `01_OTISK_TABULIEK_LEN_CITANIE.sql`: porovnaj s A3. Všetky doterajšie tabuľky majú rovnaký počet riadkov a md5; zmeniť sa smie iba `player_facilities`. Pribudli nové tabuľky `academy_*`, `staff_*`, `facility_*`.
3. Web (prihlásený): Dashboard, Jazdec, Tréning (plán sa zobrazí a spracuje), Zázemie (3/6/9/12/15 podľa ligy, tlačidlá vylepšenia zablokované), Bicykel, Sponzori (6 ponúk), Trh (100 jazdcov); `/staff` ukazuje pôvodnú prázdnu stránku; v navigácii nie je akadémia.
4. Ak čokoľvek nesedí: neopravuj naslepo, pošli mi výstup.

### E. Čo sa v tomto pláne nerobí
Nezapína sa akadémia ani personál. Nemení sa Tréning V2, Stav jazdca ani Kalendár V2. Žiadne nové mechaniky, ceny ani ekonomika. Push do `main` a nasadenie webu sú samostatné kroky na tvoj súhlas.

## 6. Riziká a ako sú pokryté
| Riziko | Pokrytie |
|---|---|
| Živé tréningové funkcie v produkcii majú iný text, než čaká oprava na mieste | A5 to zistí vopred (read-only), migrácia pri nezhode zlyhá atomicky |
| Stará verzia webu s migrovanou DB | poradie A2 (nový web skôr), tabuľka v kap. 4 |
| Dvojité násobenie úrovní zázemia | značka `facility_scale_migration`, testované (druhý beh nič nemení) |
| Chyba v polovici sekvencie | každá migrácia je transakcia, stop-pravidlo, rollbacky |
| Špecifiká Supabase | testovací projekt (B) + statická kontrola (žiadne rozšírenia ani platformové roly) |
| Triggery na `profiles` a `tour_registrations` (4 z 7) pri VYP | skúška upgradu: registrácia, odhlásenie, zmena ligy po každej migrácii; bez riadkov akadémie sa nič nezapisuje |
| Záloha sa nedá obnoviť | krok 02 a 03 balíka zálohy (pg_dump a obnova 17+) pred prvou migráciou |
| Testovací web zasiahne produkčné dáta | kontrolný zoznam samostatnosti v kroku B |
| Zmena správania existujúcich funkcií | skúška upgradu (71/0 na PG 16 aj 17.12) + `facility_scale_15` (85/0) |
