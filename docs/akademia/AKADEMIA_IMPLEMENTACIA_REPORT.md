# Mládežnícka akadémia – report implementácie (etapy 1–5)

Stav: etapy 1–5 hotové a otestované v izolovanom prostredí. **Nič nie je nasadené v produkcii.** Etapy 6–8 sa nezačali – čakajú na tvoju kontrolu tohto reportu. Základ etáp 1–4 a vzhľad akadémie si schválil 2026-12-01.

## Čo je hotové

| Etapa | Obsah | Súbory |
|---|---|---|
| 1 Zázemie 1–15 | Stupnica 1–15, prepočet existujúcich úrovní ×3 (nový manažér začína na 1), stropy líg 3/6/9/12/15, Team Center +3, nová budova Akadémia, vylepšovanie blokované vypínačom, pôvodné účinky budov zachované mapovaním (úroveň/3) | `20261130_01_facility_scale_15.sql`, `lib/facilities/*`, `app/facilities/*` |
| 2 Základ akadémie | Konfigurácia v DB, generátor kandidátov v SQL (bezpečný náhodný zdroj), týždenná ponuka (nedeľa 00:00 Bratislava, platí 7 dní, jedna na týždeň), prijať / odmietnuť / prepustiť, kapacita 3 pod zámkom, skryté dáta bez prístupu klienta, vypínač (default VYP) | `20261130_02_academy_foundation.sql`, `lib/academy/*`, `app/academy/actions.ts` |
| 3 Tréning | Automatický týždenný tréning (jadro Development V2), bonus podľa účinnej úrovne, tréner 1,00, pripravenosť 100 %, OVR po každom tréningu a história, odhaľovanie po 70/140/210 skutočných dňoch, doťahovanie v poradí a idempotentne, **hook „spracuj dlžné udalosti pred zmenou parametra“** (zmena zázemia aj zmena ligy) | `20261130_03_academy_training.sql` |
| 4 Rozhranie | Stránka `/academy`, položka v menu (skrytá, kým je vypínač VYP), prijať/odmietnuť/prepustiť s potvrdením, karta juniora, história OVR, zamknuté skupiny s dátumom odhalenia, i18n v 7 jazykoch, existujúce komponenty a farby | `app/academy/page.tsx`, `components/academy/*` |

Rollbacky: `supabase/diagnostics/academy/ROLLBACK_*.sql` (vyskúšané: odinštalovanie aj opätovné nasadenie).

## Opravy po tvojej kontrole (1–6)
1. **Rookie neskryje juniorov:** `AcademyView` pri nedostupnej akadémii ukáže varovanie, žiadneho kandidáta, ale všetkých existujúcich juniorov s možnosťou prepustenia; položka v menu je dostupná vo všetkých ligách (nový demo náhľad `?demo=3`).
2. **Mobil:** na úzkom displeji je namiesto trvalého bočného menu tlačidlo ☰ a výsuvné menu (`MobileNavDrawer`); obsah akadémie sa zalamuje (overené: žiadny horizontálny posun na 390 px, screenshoty `e5_*`).
3. **Migrácia 01** pri opakovanom spustení vytvorí prázdny hook len ak chýba; funkčný hook z migrácie 03 nikdy neprepíše (SQL test 3b).
4. **Fail-closed** zmena ligy (pozri vyššie), SQL test 3b.
5. **Test runner** (`scripts/run-tests.mjs`) hodnotí podľa kódu ukončenia, nie podľa textu „FAIL: 0“ (selftest 9 prípadov).
6. **Diagnostika pred nasadením:** jeden read-only skript `supabase/diagnostics/academy/PRED_NASADENIM_diagnostika.sql` (kompatibilita DB s migráciami, existujúce funkcie, kalendár V2, úrovne zázemia).

## Etapa 5 – juniorské preteky (migrácia `20261130_04_academy_junior_races.sql`)
- **Len skutoční juniori, žiadni počítačoví jazdci.** Junior štartuje na Tour práve vtedy, keď je hlavný jazdec manažéra na ňu prihlásený (`tour_registrations`) PRED začiatkom týždňa Tour (rovnaké pravidlo ako web: začatá Tour sa už nedá pridať) a junior bol v akadémii pred týmto týždňom. Prihlasovanie je automatické, nič sa neklikne.
- **Spracovanie** v chronologickom poradí spolu s týždenným tréningom (`academy_process_due`), v jednej transakcii, idempotentne (jeden záznam na juniora, sezónu a Tour; 6 súbežných volaní = 1 štart, +2 raz).
- **Skúsenosti:** dokončená Tour +2, nedokončená +1, nenastúpil 0 (hodnoty v `academy_config.experience_per_tour`, parita s `config.ts`), strop 200; OVR sa prepočíta a zapíše do histórie (`reason = 'tour'`).
- **Dôležité – nevymyslená mechanika:** v hre neexistuje spôsob, ako junior Tour nedokončí, preto **každý, kto nastúpi, Tour dokončí (+2)**. Stavy `dnf` (+1) a `dns` (0) sú pripravené v dátach a konfigurácii, ale nič ich nevytvára.
- **Jednoduchý výsledok (TESTOVACIE pravidlo, na schválenie):** poradie medzi skutočnými juniormi tej istej Tour, sezóny a kategórie podľa OVR po danom týždni; rovnaké OVR = rovnaké miesto; počíta sa pri čítaní, neukladá sa. Samotné preteky sa nesimulujú.
- **Zrušenie prihlášky:** pred zmazaním prihlášky hlavného jazdca sa dlžné týždne dospracujú (trigger `BEFORE DELETE`, fail-closed), takže zrušením po Tour sa štart nedá „vymazať". Mazanie jazdca (kaskáda) sa neblokuje.
- **Príprava na etapu 6:** stĺpec `academy_riders.is_successor`; nástupca trénuje o `successor_extra_years` dlhšie, ale **nepreteká** (rovnako junior nad limitom kategórie). Nastavovanie nástupcu príde v etape 6.
- **UI:** sekcia „Juniorské preteky" na stránke akadémie (nadchádzajúce štarty, výsledky: miesto z N, stav, +skúsenosti), 13 nových i18n kľúčov v 7 jazykoch, existujúce komponenty.
- Klient čítať výsledky vie len svojich juniorov; JSON neobsahuje žiadne atribúty ani skryté hodnoty.

## Dôležité zistenia a rozhodnutia

1. **Kalendár Tour (oprava Etapy 0).** V Etape 0 som čítal zastaraný `schema.sql` (týždne 2, 5, 5, 7, 9). Repozitár má Kalendár V2 (Tour v týždňoch 2, 4, 6, 8, 10), zapína sa `activate_game_calendar_v2()`. **Produkčný stav som neoveril.** Skontroluj: `select public.game_calendar_info();`. Akadémia kalendár zatiaľ nepoužíva (pretekanie juniorov je etapa 5).
2. **Vylepšovanie budov je blokované (O-A5)**, preto akadémia v produkcii ostane na úrovni 1 (bonus 0 %), kým nevznikne ekonomika. Admin účty vylepšovať môžu (testovanie).
3. **Existujúci manažéri** majú po migrácii úrovne ×3 (1→3, atď.), nový riadok pre nového manažéra začína na 1 (dôsledok O-A4). Akadémia sa tým nedotkne: jej úroveň je nová (1).
4. **Spravodlivosť (zameškané tréningy).** História úrovní ani líg sa neukladá, preto doťahovanie používa aktuálne hodnoty. Preto sa dlžné týždne vždy spracujú **pred** zmenou zázemia, **pred** zmenou ligy (trigger) a pred prepustením. Otestované (3 prípady).
5. **Vek juniora sa odvodzuje** (vek pri príchode + sezóny od príchodu), nič sa nemení pri prechode sezóny, takže neskoré doťahovanie použije správny vek.

## Predpoklady, ktoré treba potvrdiť (nie sú v zadaní doslova)

- Prvý trénovaný týždeň = prvý herný týždeň, ktorý **začína po** prijatí; týždeň sa trénuje, keď skončí.
- Skupina „Vývoj“ (po 210 dňoch) = odhad hviezdičiek potenciálu + 3-stupňový odhad trénovateľnosti (nie presné čísla).
- Skúsenosti sa odhaľujú spolu s technikou a taktikou (140 dní).
- Junior starší než limit kategórie (U19 → 19, U23 → 23) sa prestane trénovať; odchod/nástupca je etapa 6.
- Po zostupe do Rookie nové ponuky nechodia, existujúci juniori ostávajú viditeľní.
- Prepustenie je bez poplatku (financie nie sú súčasťou).
- Hook beží aj pri vypnutom vypínači (ak juniori existujú). **Opravené (bod 4 tvojich pripomienok):** chyba pri spracovaní dlžných tréningov pred zmenou ligy teraz zmenu ligy ZRUŠÍ (fail-closed), takže nikdy nevzniknú nesprávne spätné bonusy; zmena sa dá zopakovať.

## Potvrdené predpoklady (2026-12-01)
Prvý tréning po celom hernom týždni; Vývoj po 210 dňoch = odhad potenciálu + 3-stupňový odhad trénovateľnosti; skúsenosti viditeľné po 140 dňoch; prepustenie bez poplatku; dočasný koeficient trénera 1,00.

## Čo nie je hotové / čo som nemohol overiť

- Etapy 6–8 (odchod a nástupca, trh, záverečné testovanie) – nezačaté.
- Produkčný kalendár (V2?) je stále NEOVERENÝ; preteky ho čítajú z `tour_schedule`, takže pri starom kalendári (2, 5, 5, 7, 9) by štartovali v týchto týždňoch. Over pred zapnutím: `select public.game_calendar_info();`.
- Financie (ceny, pokuty, mzdy) – nie sú, ako určené.
- Reálna Supabase/Vercel prevádzka – nespustená; všetko bežalo na lokálnom Postgrese 16 a lokálnom Next serveri.
- Screenshoty sú zo vzorových údajov (`?demo=1`, len vývojový build). Červený pruh „Termíny sa nedajú overiť“ na nich je preto, že lokálne nie je databáza.
- `npm run web:build` v sandboxe padá na sťahovaní písma Manrope z Google Fonts (sieť); pri zmockovaných písmach build prešiel. Na Vercel to problém nie je.
- Starý `sponsors/catalog.test.ts` padá aj bez mojich zmien (overené `git stash`); nesúvisí s akadémiou, neopravoval som ho.

Podrobnosti testov: `AKADEMIA_TESTY_A_SIMULACIA.md`. Nasadenie: `AKADEMIA_NASADENIE.md`.
