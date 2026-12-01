# Mládežnícka akadémia – report implementácie (etapy 1–6)

Stav: etapy 1–6 hotové a otestované v izolovanom prostredí. **Nič nie je nasadené v produkcii.** Etapy 7–8 (trh, záverečné testovanie) sa nezačali – čakajú na tvoju kontrolu tohto reportu. Základ etáp 1–4, vzhľad akadémie a etapu 5 + opravy 1–6 si schválil 2026-12-01.

## Čo je hotové

| Etapa | Obsah | Súbory |
|---|---|---|
| 1 Zázemie 1–15 | Stupnica 1–15, prepočet existujúcich úrovní ×3 (nový manažér začína na 1), stropy líg 3/6/9/12/15, Team Center +3, nová budova Akadémia, vylepšovanie blokované vypínačom, pôvodné účinky budov zachované mapovaním (úroveň/3) | `20261130_01_facility_scale_15.sql`, `lib/facilities/*`, `app/facilities/*` |
| 2 Základ akadémie | Konfigurácia v DB, generátor kandidátov v SQL (bezpečný náhodný zdroj), týždenná ponuka (nedeľa 00:00 Bratislava, platí 7 dní, jedna na týždeň), prijať / odmietnuť / prepustiť, kapacita 3 pod zámkom, skryté dáta bez prístupu klienta, vypínač (default VYP) | `20261130_02_academy_foundation.sql`, `lib/academy/*`, `app/academy/actions.ts` |
| 3 Tréning | Automatický týždenný tréning (jadro Development V2), bonus podľa účinnej úrovne, tréner 1,00, pripravenosť 100 %, OVR po každom tréningu a história, odhaľovanie po 70/140/210 skutočných dňoch, doťahovanie v poradí a idempotentne, **hook „spracuj dlžné udalosti pred zmenou parametra“** (zmena zázemia aj zmena ligy) | `20261130_03_academy_training.sql` |
| 4 Rozhranie | Stránka `/academy`, položka v menu (skrytá, kým je vypínač VYP), prijať/odmietnuť/prepustiť s potvrdením, karta juniora, história OVR, zamknuté skupiny s dátumom odhalenia, i18n v 7 jazykoch, existujúce komponenty a farby | `app/academy/page.tsx`, `components/academy/*` |
| 5 Juniorské preteky | Snímka juniorov pri registrácii hlavného jazdca, výsledky etáp z atribútov + profil etapy + pevná náhodnosť, etapové a celkové poradie, ohraničené dokončovanie Tour, skúsenosti +2 | `supabase/migrations/20261130_04_*`, `lib/academy/*`, sekcia pretekov v `AcademyView` |
| 6 Odchod a nástupca | Povinný vekový odchod (stav `departed`, bez ceny, nemaže sa), 1 nástupca, zmena / zrušenie, UI | `supabase/migrations/20261130_05_*`, `AcademyActions`, `AcademyView` |

Rollbacky: `supabase/diagnostics/academy/ROLLBACK_*.sql` (vyskúšané: odinštalovanie aj opätovné nasadenie).

## Opravy po tvojej kontrole (1–6)
1. **Rookie neskryje juniorov:** `AcademyView` pri nedostupnej akadémii ukáže varovanie, žiadneho kandidáta, ale všetkých existujúcich juniorov s možnosťou prepustenia; položka v menu je dostupná vo všetkých ligách (nový demo náhľad `?demo=3`).
2. **Mobil:** na úzkom displeji je namiesto trvalého bočného menu tlačidlo ☰ a výsuvné menu (`MobileNavDrawer`); obsah akadémie sa zalamuje (overené: žiadny horizontálny posun na 390 px, screenshoty `e5_*`).
3. **Migrácia 01** pri opakovanom spustení vytvorí prázdny hook len ak chýba; funkčný hook z migrácie 03 nikdy neprepíše (SQL test 3b).
4. **Fail-closed** zmena ligy (pozri vyššie), SQL test 3b.
5. **Test runner** (`scripts/run-tests.mjs`) hodnotí podľa kódu ukončenia, nie podľa textu „FAIL: 0“ (selftest 9 prípadov).
6. **Diagnostika pred nasadením:** jeden read-only skript `supabase/diagnostics/academy/PRED_NASADENIM_diagnostika.sql` (kompatibilita DB s migráciami, existujúce funkcie, kalendár V2, úrovne zázemia).

## Etapa 5 – juniorské preteky (migrácia `20261130_04_academy_junior_races.sql`), upravená po tvojej kontrole 2026-12-01
Schválené a nezmenené: len skutoční juniori (žiadni počítační jazdci), automatická registrácia, každý štartujúci Tour dokončí (+2 skúsenosti), mechanizmus odstúpenia sa neimplementuje (`dnf` +1 a `dns` 0 sú len pripravené v dátach a konfigurácii).

**Úprava 1 – kto štartuje = stav akadémie v okamihu registrácie hlavného jazdca.** Pri vložení registrácie (`tour_registrations`) sa zapíše záznam („snímka“) pre každého aktívneho juniora, ktorý už bol v akadémii (`accepted_at <= registered_at`) a v týždni Tour spĺňa vekový limit svojej kategórie. Junior prijatý neskôr počká na ďalšiu Tour. Registrácia hlavného jazdca sa kvôli akadémii nikdy nezablokuje (chyba je len varovanie). Záznam sa zruší, keď sa registrácia zmaže pred koncom týždňa Tour, alebo keď junior opustí akadémiu (prepustený / odišiel). Registrácia zmazaná po skončení Tour: dlžné týždne sa najprv dospracujú, výsledok ostane.

**Úprava 2 – nástupca môže pretekať**, kým spĺňa vekový limit svojej kategórie (U19 ≤ 19, U23 ≤ 23). Po prekročení už nepreteká (nástupca ani bežný junior); trénuje len nástupca.

**Úprava 3 – jednoduchý výsledkový výpočet (TESTOVACÍ, na schválenie), bez plnej simulácie:**
- Pre každú etapu Tour: `skóre = BaseSegmentSkill(atribúty, terén etapy) + náhodnosť`. `BaseSegmentSkill` = váhy tabuliek pretekového enginu (`packages/race-engine/src/config/segmentSkills.ts`: flat / hilly / mountain / classics – flat a hilly sú tam označené ako PLACEHOLDER, takže výsledky sú len také isté ako ich ratifikácia), skopírované do `academy_config.race_weights`; profil etáp z `data/tours.ts` v `academy_config.tour_stage_profiles`. Obe kópie testuje paritný test.
- Náhodnosť = rovnomerné číslo v ⟨−1; 1⟩ × amplitúda (TESTOVACIE 4 body atribútu), odvodené z hashu (záznam, etapa): **vždy rovnaké**, nikdy sa nežrebuje znova pri načítaní stránky.
- Skóre sa uloží raz pri spracovaní týždňa Tour z atribútov na konci toho týždňa (pred skúsenosťami za túto Tour). Poradie etáp a celkové poradie (súčet skóre etáp; rovnaký súčet = rovnaké miesto) sa počíta z uložených skóre, osobitne pre každú Tour, sezónu a kategóriu. Klient dostane len MIESTA, nie skóre ani atribúty.
- Poradie sa ukáže, až keď je **konečné** (nič v skupine nečaká na spracovanie). Skupina účastníkov sa uzavrie začiatkom týždňa Tour (záznamy vznikajú len z registrácií pred ním), preto sa konečné poradie už nemení.

**Úprava 4 – žiadne neohraničené spracovanie.** Funkcia, ktorá spracúvala všetkých manažérov, sa zrušila. Zobrazenie výsledkov spracuje (a) vlastných juniorov a (b) najviac `finalize_batch` (TESTOVACIE 20) čakajúcich manažérov skupiny Tour, na ktorej sa zúčastnil, nikdy nie „všetkých“. Opakované načítanie postupne dokončí skupinu, kým nie je konečná. Pri čakaní sa zobrazí „čakáme na ostatných účastníkov (N)“. Záznam, ktorý sa už nedá odpretekať (napr. junior nad limitom), sa zruší (poistka), aby skupina nikdy nečakala donekonečna. Súbežne sa jedna skupina uzatvára najviac raz (advisory lock), spracovanie manažéra má vlastný zámok. Spravodlivosť: výsledok juniora závisí len od jeho vlastného stavu na konci týždňa (rovnaký pri okamžitom aj neskoršom dopočítaní), nie od poradia načítania stránok. Ako pri tréningu platí obmedzenie, že história úrovní zázemia sa neukladá (pozri bod 4 nižšie).

Ďalej: skúsenosti +2 (strop 200), OVR sa prepočíta a zapíše do histórie (`reason = 'tour'`), idempotencia, 6 súbežných volaní = 1 štart.

## Etapa 6 – povinný vekový odchod a nástupca (migrácia `20261130_05_academy_departure.sql`)
- **Odchod:** U19 odchádza pri prechode na vek 20, U23 pri prechode na vek 24 (vek sa odvodzuje, prechod je ZAČIATOK sezóny). Spracuje sa lenivo po dotrénovaní všetkých týždňov pred prechodom, `left_at` = začiatok sezóny prechodu (neskoré dopočítanie je spravodlivé).
- **Dočasný bezpečný stav (prestupový trh a ekonomika ešte nie sú):** `status = 'departed'`, `left_reason = 'age'`. Jazdec sa **nemaže**, jeho záznam a skryté dáta ostávajú pre etapu 7, **nezaberá miesto** v akadémii, netrénuje a nepreteká. **Žiadna cena, poplatok ani pokuta** (nič nevymýšľam). Zobrazuje sa v sekcii „Odišli z akadémie – čaká na prestupový trh“. Nič sa nepredáva ani neponúka.
- **Nástupca:** najviac jeden na manažéra (databázový unikátny index); `academy_set_successor` (zmena = nahradenie predchádzajúceho), `academy_clear_successor` (zrušenie). Nástupca môže zostať o rok dlhšie (20 pri U19, 24 pri U23), ďalej trénuje, obsadzuje jedno zo 3 miest, pretekať môže len v rámci vekového limitu kategórie. Nadlimitný junior opustí akadémiu okamžite, keď sa nástupníctvo zruší alebo sa nástupca nahradí; pri odchode sa zrušia jeho čakajúce štarty. Pri vypnutom vypínači sú funkcie odmietnuté, klient nemôže meniť príznak priamo.
- **Automatické nahradenie hlavného jazdca NIE JE aktívne** (systém zmlúv nie je dokončený); nič v tabuľke `riders` sa nemení (testované).
- UI: na karte juniora „Povinný odchod: dátum (pri dovŕšení N rokov)“, plaketa Nástupca, tlačidlo Určiť za nástupcu / Zrušiť nástupníctvo s potvrdením (aj upozornenie, že nadlimitný junior okamžite odíde), sekcia „Odišli z akadémie“; 24 nových i18n kľúčov v 7 jazykoch.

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
- Junior nad limitom kategórie (U19 → 19, U23 → 23) opustí akadémiu na začiatku sezóny prechodu (etapa 6); nástupca smie zostať o rok dlhšie.
- Po zostupe do Rookie nové ponuky nechodia, existujúci juniori ostávajú viditeľní.
- Prepustenie je bez poplatku (financie nie sú súčasťou).
- Hook beží aj pri vypnutom vypínači (ak juniori existujú). **Opravené (bod 4 tvojich pripomienok):** chyba pri spracovaní dlžných tréningov pred zmenou ligy teraz zmenu ligy ZRUŠÍ (fail-closed), takže nikdy nevzniknú nesprávne spätné bonusy; zmena sa dá zopakovať.

### Nové predpoklady z etáp 5–6 na potvrdenie
- Nástupcom môže byť ľubovoľný aktívny junior (aj mladý; účinok má až pri dosiahnutí limitu).
- Junior, ktorý bol v akadémii pri registrácii, ale pred Tour ju opustil (prepustený / odišiel), nezačne; záznam sa zruší.
- Váhy terénu sú z enginu (flat / hilly sú tam PLACEHOLDER), amplitúda náhodnosti 4 body atribútu a celkové poradie = súčet skóre etáp sú TESTOVACIE hodnoty.
- Tieto veľkosti (`finalize_batch` 20) sú TESTOVACIE.
- Povinný odchod sa vykoná na začiatku sezóny prechodu aj keď manažér príde neskôr (nič sa nemení spätne).

## Potvrdené predpoklady (2026-12-01)
Prvý tréning po celom hernom týždni; Vývoj po 210 dňoch = odhad potenciálu + 3-stupňový odhad trénovateľnosti; skúsenosti viditeľné po 140 dňoch; prepustenie bez poplatku; dočasný koeficient trénera 1,00.

## Čo nie je hotové / čo som nemohol overiť

- Etapy 7–8 (trh, záverečné testovanie) – nezačaté. Povinný odchod čaká na trh v stave `departed`; ceny ani pokuty nie sú.
- Automatické nahradenie hlavného jazdca – zámerne neaktívne.
- Produkčný kalendár (V2?) je stále NEOVERENÝ; preteky ho čítajú z `tour_schedule`, takže pri starom kalendári (2, 5, 5, 7, 9) by štartovali v týchto týždňoch. Over pred zapnutím: `select public.game_calendar_info();`.
- Financie (ceny, pokuty, mzdy) – nie sú, ako určené.
- Reálna Supabase/Vercel prevádzka – nespustená; všetko bežalo na lokálnom Postgrese 16 a lokálnom Next serveri.
- Screenshoty sú zo vzorových údajov (`?demo=1`, len vývojový build). Červený pruh „Termíny sa nedajú overiť“ na nich je preto, že lokálne nie je databáza.
- `npm run web:build` v sandboxe padá na sťahovaní písma Manrope z Google Fonts (sieť); pri zmockovaných písmach build prešiel. Na Vercel to problém nie je.
- Starý `sponsors/catalog.test.ts` padá aj bez mojich zmien (overené `git stash`); nesúvisí s akadémiou, neopravoval som ho.

Podrobnosti testov: `AKADEMIA_TESTY_A_SIMULACIA.md`. Nasadenie: `AKADEMIA_NASADENIE.md`.
