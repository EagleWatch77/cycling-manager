# Redizajn zázemia – v0.2.12 – report

Dátum: 2026-12-16. Vetva `feature/krok-a`, **lokálny commit, nič nepushnuté, nič nenasadené, žiadna migrácia**.
Nemenil som pretekový engine, ekonomiku, vývoj jazdcov, personálne bonusy ani databázu. Nevytvoril som žiadnu simuláciu.

## 1. Zoznam zmien

**Stránka Zázemie (`/facilities`)**
- Nadpis „Zázemie" s ikonou, **bez horného bannera** (`banner={false}`) a **bez obrázkov budov**. Súbory v `public/ground/` som fyzicky nemazal.
- Panely v štýle Domova (biela karta, svetlotyrkysové záhlavie, tmavomodré texty, tyrkysové hodnoty): hlavný panel Tímového centra na celú šírku, pod ním Tréningové centrum, Regeneračné centrum a Technické zázemie vedľa seba, potom Mládežnícka akadémia (len podľa pravidiel). Na mobile jeden stĺpec, **bez horizontálneho posúvania** (overené na 390 px aj 1440 px).
- Každý panel: názov + ikona, „Úroveň X/Y", segmentový ukazovateľ, aktuálne účinky, účinky najbližšieho dostupného vylepšenia (`teraz → po vylepšení`), tlačidlo Vylepšiť. Žiadne tabuľky úrovní ani dlhé popisy.
- Zobrazujú sa **iba úrovne ligy**: Rookie 1–3, Amateur 1–6, Continental 1–9, Pro 1–12, Elite 1–15. Žiadne zamknuté úrovne, ich bonusy ani ceny.
- Pri limite Tímového centra +3: „Ďalšia úroveň (5) vyžaduje vyššie Tímové centrum. Teraz umožňuje najviac úroveň 4." Pri ligovom maxime: „Dosiahnuté maximum ligy".
- Po zostupe: ukazovateľ a bonusy podľa **účinnej** úrovne, pod nimi poznámka „Vybudovaná úroveň 9. V aktuálnej lige platí 3; po návrate do vyššej ligy sa účinok obnoví."
- Tímové centrum: bez kapacít jazdcov a personálu; ukazuje maximálnu úroveň závislých budov (a po vylepšení, ako vzrastie). Úspora prevádzkových nákladov sa nezobrazuje, kým nie je definovaná.
- Technické zázemie: tri plánované účinky; poznámka, že sprievodné vozidlo je jeho súčasťou (žiadny samostatný nákup).
- Akadémia: nezobrazuje sa v Rookie (výnimka: zostup s existujúcimi juniormi), nezaložená akadémia ponúka založenie, založená ukazuje úroveň, rozvojový bonus a obsadenosť vo formáte 0/3 až 3/3 (kapacita z `ACADEMY_CAPACITY`). Nepodlieha limitu Tímového centra.
- Potvrdzovacie okno vylepšenia: názov, úroveň X → Y, porovnanie účinkov teraz/po vylepšení, cena a zmena prevádzkových nákladov **iba ak sú definované** (dnes nie sú), Zrušiť / Potvrdiť.
- Týždenné prevádzkové náklady: pripravené miesto v modeli (`labels.operatingCost`, `operatingCostChange`), dnes sa nič nezobrazuje.

**Skauting**
- Odstránená položka z navigácie; panel zo Zázemia; `/scouting` teraz len presmeruje na `/facilities`.
- Nezmenené: stĺpec `scouting_level`, databázová funkcia, trh jazdcov, odhady potenciálu pri jazdcoch (`lib/facilities/scouting.ts`).

**Spoločný zdroj bonusov**
- Nový `lib/facilities/designBonus.ts`: schválená krivka (0/10/20/…/100 %) + maximá. Každý panel berie hodnoty odtiaľ. Test overuje, že krivka × +20 % presne zodpovedá existujúcej tabuľke akadémie.
- Nový `lib/facilities/panelModel.ts` (ktoré úrovne sa zobrazia, stav vylepšenia, vybudovaná vs. účinná) a `lib/facilities/panels.ts` (skladanie panelov, testovateľné bez databázy).

**Funkčné vs. plánované účinky**
- Rozvojový bonus akadémie je **aktívny** (už funguje, rovnaká krivka).
- Účinky Tréningového, Regeneračného centra a Technického zázemia sú **schválené/pracovné, no neimplementované**: každý riadok má štítok „Plánované" a panel poznámku „ešte nie sú v hre aktívne".
- Tréning a regenerácia majú pod tým riadok „V hre dnes: …" (existujúci kvalitatívny text, bez čísel).

**i18n**: 27 nových kľúčov vo všetkých 7 jazykoch, upravené `facilities.teamCenterDesc` (už nehovorí o kapacite) a `facilities.lockedTeamCenter`. `i18n:check`: 1136 kľúčov × 7 jazykov. V paneloch nie je natvrdo zapísaný žiadny text.

**Odstránené/nahradené súbory**: `components/facilities/FacilityCard.tsx` (nahradený `FacilityPanel.tsx`).

## 2. Výsledky testov (spustené v tomto prostredí)
- `node scripts/run-tests.mjs` (celý balík web): **80 OK, 0 chýb** (vrátane nových `designBonus.test.ts` 15, `panelModel.test.ts` 26, `panels.test.tsx` 48 kontrol a upraveného `TeamSwitch.test.tsx`).
- `npm run engine:test`: 139/139. `npm run typecheck`: bez chýb. `i18n:check`: OK.
- `npm run web:build`: úspešný. **Poznámka:** v tomto prostredí je blokovaný Google Fonts, preto som na build použil lokálnu atrapu písma cez premennú prostredia `NEXT_FONT_GOOGLE_MOCKED_RESPONSES` (v repozitári sa nič nezmenilo); na Verceli to funguje bežne.
- Scenáre pokryté testom: Rookie L1; Rookie max 3; všetkých päť ligových limitov; limit Tímového centra +3 (blokované aj odblokované); zostup s vyššími úrovňami a návrat; nezávislý limit akadémie; založená/nezaložená akadémia; zostup s existujúcimi juniormi; neaktívna ekonomika (žiadne sumy, tlačidlo vypnuté); admin (testovanie funguje, označený); žiadne obrázky; žiadny Skauting; 7 jazykov bez chýbajúcich kľúčov.
- Mobil/desktop: snímky 390 px a 1440 px, kontrola `scrollWidth == clientWidth` pre všetkých 8 scenárov.
- **Čo som neoveril:** beh proti živej databáze (snímky sú vyrenderované zo skutočných komponentov cez náhľad, nie z bežiacej aplikácie, ako pri v0.2.10) a skutočné presmerovanie `/scouting` v prehliadači (štandardné `redirect()` z Next, build ho obsahuje).
- Zobrazovanie nezávisí od nových stĺpcov: stránka číta tie isté stĺpce ako doteraz (`academy_level` s predvolenou 1), takže beží aj nad schémou 1–5 (uložená úroveň sa jednoducho orezá na limit ligy a zobrazí sa poznámka o vybudovanej úrovni).

## 3. Snímky (`docs/zazemie/snimky_v0212/`, každý desktop + mobil)
01 Rookie L1 · 02 Rookie maximum 3 · 03 Continental · 04 Elite 15 + akadémia · 05 obmedzenie Tímovým centrom · 06 zostup do Rookie s vybudovanou úrovňou 9 · 07 potvrdzovacie okno · 08 Amateur s ponukou na založenie akadémie. (Logo vľavo je v náhľade rozbité len preto, že náhľad nemá obrázky; v hre ho má.)

## 4. Nesúlady schváleného návrhu s produkčným kódom (zdokumentované, neriešené)
1. **Tréning a regenerácia v hre dnes** fungujú podľa starých schodov (úroveň ÷ 3; vekové pásma 15/10/5/3 %; regenerácia +5…+20 %), nie podľa schválených +25 %/−30 % a +30 %/+20 %. Preto sú nové čísla označené „Plánované".
2. **Technické zázemie**: v kóde sú staré účinky (−riziko, zľava na opravu) a neexistuje systém porúch na pretekoch, ktoré by tri nové účinky využili.
3. **Skauting**: typ `FacilityId`, SQL funkcia `upgrade_facility('scouting')`, `getMyFacilities()` a `scouting.ts` ostávajú (kompatibilita s databázou, odhady pri jazdcoch). UI už nijako nevie Skauting vylepšiť; DB ho technicky ešte prijme.
4. **Konštanty kapacity Tímového centra** (`TEAM_CENTER_*_CAPACITY` v `config.ts`) zostali v kóde nepoužité; ich zmazanie je mimo rozsahu.
5. ~~Akadémia nemá kapacitu~~ **OPRAVENÉ v v0.2.12.1:** kapacita 3 aktívni juniori spolu pre U19 aj U23 existuje (`ACADEMY_CAPACITY` v `lib/academy/config.ts`, `academy_cfg('capacity')` a kontrola `academy_full` v `20261130_02_academy_foundation.sql`, `AKADEMIA_FINALNE_PRAVIDLA.md`). Pôvodné tvrdenie bolo moje zlé zistenie.
6. **Neaktívna ekonomika**: nie je schválená žiadna cena, preto `upgradePrice()` vracia `undefined` a nič sa nezobrazuje.
7. Staré, teraz nepoužité i18n kľúče (`facilities.subtitle`, `storedLevelNote`, `scoutingDesc`…) som nemazal.

## 5. Otvorené otázky
1. (uzavreté) Bonusy najbližšej úrovne ostávajú viditeľné aj pri vypnutej ekonomike, ak sú v rámci ligových limitov a limitu Tímového centra (rozhodnutie majiteľa).
2. Presný text pri riadku „V hre dnes" a to, či ho po implementácii nových bonusov odstrániť.
3. Čo so skautingom v `upgrade_facility()` a `scouting_level` (neskoršia migrácia, vyžaduje súhlas) a Premium skauting.
4. Kedy a ako zobraziť úsporu nákladov Tímového centra a prevádzkové náklady (po návrhu ekonomiky).
5. (uzavreté) Kapacita akadémie je schválená: 3.
