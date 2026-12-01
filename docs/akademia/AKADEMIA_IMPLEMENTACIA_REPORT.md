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

## Prepínač tímov a dobrovoľné založenie akadémie (zadanie z 2026-12-01, vetva `feature/prepinac-timov`; migrácia `20261201_06_academy_founding.sql`)

Použitá je existujúca akadémia (žiadny druhý systém): rovnaké tabuľky, funkcie, komponenty a štýl. Mení sa len navigácia, stav „akadémia založená“ a rozdelenie stránky akadémie na päť stránok.

**Databáza (migrácia 06)**
- Tabuľka `academy_manager_state` (RLS, bez prístupu klienta): `founded_at`, `prompt_dismissed_at`, `last_team`. Globálny vypínač `academy_settings.enabled` ostáva samostatne.
- `academy_found()` – dobrovoľné, atomické (advisory zámok) a opakovateľné; liga sa kontroluje na serveri (Amateur = U23, Continental / Pro / Elite = U19, Rookie nič); bez ceny a bez transakcie; úroveň sa nemení (ostáva 1).
- `academy_dismiss_prompt()` („Možno neskôr“), `academy_set_team()` (server odmietne `academy`, kým nie je prístupná), `academy_my_state()` (všetko pre obal stránky jedným volaním), `academy_is_founded()`, `academy_is_accessible()`.
- Kandidáti a prijatie (`academy_claim_weekly_offer`, `academy_accept_offer`) vyžadujú založenú akadémiu (`academy_not_founded`). Bránu zavádza migrácia 02 ako prázdny zástupca (aby sa nepísala dvakrát), migrácia 06 ju nahradí skutočnou kontrolou; opakované spustenie 02 skutočnú kontrolu neprepíše (testované).
- **Existujúce dáta sa zachovajú:** manažér, ktorý už má juniorov, ponuky alebo postavenú akadémiu nad úroveň 1, sa zapíše ako ZALOŽENÝ. Opakované spustenie migrácie to zopakuje bez škody. Rollback: `supabase/diagnostics/academy/ROLLBACK_academy_founding.sql` (juniori, ponuky a úrovne sa nedotknú).

**Pravidlá viditeľnosti (server rozhoduje, menu nie je bezpečnosť)**
- Prepínač a stránky `/academy*` sú prístupné, keď: vypínač ZAP, akadémia založená a (liga má akadémiu ALEBO manažér má ešte aktívnych juniorov). Priama adresa bez práva presmeruje na hlavný tím; databázové funkcie odmietnu aj priame volanie.
- Okno „Odomkol si mládežnícku akadémiu!“ sa ukáže, kým manažér môže akadémiu založiť a nestlačil „Možno neskôr“; typ (U23 / U19) určuje aktuálna liga. Neskôr sa zakladá kartou v Zázemí hlavného tímu (pri hodnote `can_found`).
- Zostup do Rookie: kandidáti sa zastavia, juniori ostanú dostupní, prepínač ostane, kým je aspoň jeden aktívny junior; po odchode posledného zmizne. Postavená úroveň ostáva; po novom postupe sa nezakladá znova (jedna akadémia, nikdy dve).
- Amateur ⇄ Continental: nový kandidát aj prepínač podľa novej kategórie; existujúci juniori si nechajú kategóriu, úroveň aj kapacitu 3.

**Web**
- Hlavné menu je nezmenené a NEOBSAHUJE „Mládežnícka akadémia“. Menu akadémie (rovnaký štýl): PRETEKY – Domov, Juniori, Preteky, Kalendár; AKADÉMIA – Nové talenty. Rebríčky a Absolventi sa NEZOBRAZUJÚ (bez funkcie, žiadne mŕtve odkazy). Žiadne Financie, Personál, Sponzori, Skauting, Trh ani Zázemie.
- Prepínač `[Hlavný tím][Akadémia U23|U19]` pod hornou lištou na všetkých stránkach (desktop aj mobil), vybraný tím je vyplnený. Posledný vybraný tím sa pamätá na serveri; nový vstup do aplikácie (po prihlásení, záložka) otvorí akadémiu, ak bola naposledy vybraná a je stále dostupná. Pohyb v aplikácii nikdy nepresmerováva.
- `/academy` (Domov): názov s U19 / U23, obsadenosť, prehľad juniorov, kandidát, ďalší kandidát, posledné výsledky, nadchádzajúce štarty, informačná karta úrovne (postavená, účinná, maximum ligy, bonus, kapacita) s tlačidlom „Prejsť do zázemia hlavného tímu“ (prepne na hlavný tím a otvorí Zázemie). V akadémii nie je žiadne tlačidlo na stavbu.
- `/academy/juniors`, `/races`, `/calendar` (viazaný na kalendár hlavného tímu, bez ručnej registrácie, taktiky či simulácie naživo), `/talents` (prijať / odmietnuť, plná akadémia vyžaduje uvoľniť miesto).
- Zázemie hlavného tímu: karta Akadémia sa ukáže len založenej akadémii (v lige s akadémiou alebo s ostávajúcimi juniormi); manažér, ktorý ju môže založiť, vidí kartu založenia. Karta Akadémia je súčasťou tejto nenasadenej práce, takže v produkcii sa nič nemení.
- Nové texty: 32 kľúčov × 7 jazykov.

**Testy a výsledky (lokálne, nič nenasadené)**
- SQL: `academy_founding.test.sh` 57 PASS (scenáre 1–13 zo zadania + rollback / opätovné spustenie), staré testy po úprave pomocníka `mkmgr` (zakladá stav „založená“): foundation 102, training 42, races 62, departure 49 PASS.
- TS: `TeamSwitch.test.tsx` 32 (menu, prepínač, okno, stránky, scény), `AcademyView.test.tsx` 39; celá sada 75 OK z 76 (starý `sponsors/catalog.test.ts` padá bez súvislosti s touto prácou); typecheck 0 chýb; `i18n:check` OK (7 jazykov × 1044 kľúčov); `next build` OK (s mockovanými písmami).
- Scenáre zo zadania: 1 Rookie bez akadémie, 2 prvý postup, 3 odloženie, 4 neskoršie založenie, 5 opakované kliknutie (6 paralelných volaní → 1 založenie), 6–8 prepínanie a zmeny líg, 9–11 zostup / posledný junior / opätovný postup, 12 priama adresa a vypínač: SQL test; 13 zdieľané zázemie, 14 mobil, 15 funkcie hlavného tímu: TS test + screenshoty (hlavné menu nezmenené).

**Predpoklady na potvrdenie**
- Okno sa ukáže na ktorejkoľvek stránke hlavného tímu (nielen na Domove), kým nie je založené alebo odložené.
- Pri vypnutom vypínači sa nezobrazí nič z novej funkcie (ani karta v Zázemí).
- Presmerovanie podľa posledného tímu platí len pre vstup na `/dashboard` bez odkazujúcej stránky z aplikácie.
- Tlačidlá okna a Zázemia po úspechu obnovia stránku.

## Záverečné opravy pred testovacím nasadením (2026-12-01, po schválení prepínača)

**1. Etapa 5 – spracovanie a súbeh (migrácie 04 a 05 sa zmenili)**
- *Celkový limit:* limit `finalize_batch` (20 manažérov, testovacia hodnota) platil na JEDNU skupinu Tour, takže požiadavka s viacerými Tour mohla spracovať násobok. Teraz je to jeden rozpočet na celú požiadavku (zvyšok sa odpočítava skupinám od najnovšej sezóny). Test: dve skupiny po 12 manažéroch, limit 5 → spracovaných 5 manažérov celkovo (pôvodný kód 10).
- *Deadlock:* (a) čítanie výsledkov už nikdy nečaká na manažéra, ktorého práve spracúva iný (try-lock, preskočí sa a dokončí neskôr; test: požiadavka sa vráti pod 4 s, pôvodný kód čakal 5 s); (b) poradie zámkov je všade `academy_train` → `academy_cap` (nástupca a jeho zrušenie boli opačne než prepustenie, čo vo vlastnom teste spôsobilo skutočný deadlock pri súbežnom prepustení a určení nástupcu; teraz 0 deadlockov v 3 kolách po 6 súbežných volaní).
- *Výsledok juniora, ktorý odíde počas Tour:* odchod pred začiatkom Tour štart zruší; odchod počas už začatej Tour (herný týždeň je aktuálny alebo starší) junior Tour OKAMŽITE odpretekuje s tým, čo má, výsledok sa uloží a ostane na stránke aj po odchode; hotové výsledky sa nedotknú a skupina nikdy nečaká na odídeného. Prepustenie navyše vždy najprv natrénuje dlžné týždne (hotové už v migrácii 03).
- Nové testy v `academy_races.test.sh` (sekcia 11) som spustil aj proti starým verziám 04 a 05: zlyhali (9 kontrol), na novom kóde prechádzajú.

**2. Diagnostika kalendára V2 bola nepresná a je opravená.** Pôvodná kontrola porovnávala len množinu týždňov (2, 4, 6, 8, 10), nie priradenie Tour, nevidela nesúlad príznaku a tabuľky a neukazovala konflikty. Teraz sú samostatné riadky: presné priradenie Highlands 2 / Danube 4 / Coastal 6 / Northern Crown 8 / Silver Horizon 10; príznak `calendar_v2_active` (vrátane NESÚLADU príznaku a tabuľky); počet riadkov `calendar_v2_conflicts()` (len informácia). Overené na 4 stavoch databázy: čerstvé migrácie (starý kalendár 2, 5, 5, 7, 9 → WARN), starý kalendár, po `activate_game_calendar_v2`, a ručne posunutá Tour pri zapnutom príznaku → WARN s nesúladom. **Dôležité zistenie:** po spustení migrácií ostáva kalendár STARÝ (Danube a Coastal v tom istom týždni 5), kým sa vedome nespustí `select public.activate_game_calendar_v2();`. Na ostrej databáze to musíš skontrolovať a rozhodnúť ty; akadémia pre správne preteky V2 potrebuje.

**3. Screenshoty** v `docs/akademia/screenshoty/` sú nové (17 záberov z aktuálneho kódu; staré, sponzorské a chybové snímky sú odstránené): 01 Rookie bez akadémie, 02 okno založenia, 03 hlavný tím s prepínačom, 04 akadémia U23, 05 akadémia U19, 06 samostatné menu, 07 juniori a detaily, 08 a 09 Zázemie hlavného tímu (založená akadémia / možnosť založenia), 10 a 11 mobil, 12 mobilné menu, 13 a 14 Rookie po zostupe s juniormi, 15–17 Nové talenty, Preteky, Kalendár. Všetky vracajú stav 200 (overené skriptom). Sú zo vzorových údajov bez databázy; červený pruh „Termíny sa nedajú overiť“ je preto, že lokálne nie je databáza.

**4. Testovacie nasadenie:** `AKADEMIA_TESTOVACIE_NASADENIE.md` a SQL v `supabase/staging/` (celá databáza do nového Supabase projektu overená na čistom Postgrese 16, presun testera medzi ligami overený).

**5. Rollbacky:** poradie 06 → 05 → 04 → 03 → 02 → 01 overené (6 z 6 bez chyby, 0 zvyšných objektov akadémie, opätovné nasadenie prešlo). Zistil som, že po zrušení 02 ostávali dve prázdne funkcie (`academy_require_founded`, `academy_after_due_junior`); rollback 02 ich teraz maže.

**Výsledky testov (finálny beh):** SQL: facility 85, foundation 102, training 42, races 77, departure 49, founding 57 – všetko PASS; TS 75 OK z 76 (starý `sponsors/catalog.test.ts`); typecheck 0 chýb; i18n OK (1044 kľúčov × 7); `next build` OK.

## Čo nie je hotové / čo som nemohol overiť

- Etapy 7–8 (trh, záverečné testovanie) – nezačaté. Povinný odchod čaká na trh v stave `departed`; ceny ani pokuty nie sú.
- Automatické nahradenie hlavného jazdca – zámerne neaktívne.
- Produkčný kalendár (V2?) je stále NEOVERENÝ; preteky ho čítajú z `tour_schedule`, takže pri starom kalendári (2, 5, 5, 7, 9) by štartovali v týchto týždňoch. Over pred zapnutím: `select public.game_calendar_info();`.
- Financie (ceny, pokuty, mzdy) – nie sú, ako určené.
- Reálna Supabase/Vercel prevádzka – nespustená; všetko bežalo na lokálnom Postgrese 16 a lokálnom Next serveri.
- Screenshoty sú zo vzorových údajov (`?demo=1|2|3|4` a cookie `dev_academy_scene`, len vývojový build; v produkcii sa nečítajú). Červený pruh „Termíny sa nedajú overiť“ na nich je preto, že lokálne nie je databáza.
- `npm run web:build` v sandboxe padá na sťahovaní písma Manrope z Google Fonts (sieť); pri zmockovaných písmach build prešiel. Na Vercel to problém nie je.
- Starý `sponsors/catalog.test.ts` padá aj bez mojich zmien (overené `git stash`); nesúvisí s akadémiou, neopravoval som ho.

Podrobnosti testov: `AKADEMIA_TESTY_A_SIMULACIA.md`. Nasadenie: `AKADEMIA_NASADENIE.md`.
