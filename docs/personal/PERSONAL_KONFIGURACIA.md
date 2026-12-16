# Personál V1: konfigurácia platov a budúcich bonusov

**Všetky hodnoty sú testovacie (BALANCE_PLACEHOLDER).** Žiadna nie je finálna a žiadna sa nestrháva z účtu klubu: platy sa len zobrazujú ako predbežné.

## Kde sú čísla
Jediný zdroj pravdy je tabuľka `public.staff_config` (migrácia `20261202_07`). Klient ju nevidí (RLS bez politiky, žiadne oprávnenie, funkcia `staff_cfg()` je len pre server). Zrkadlo `apps/web/src/lib/staff/config.ts` slúži iba pre simulácie a testy; test `formulas.test.ts` porovnáva zrkadlo priamo s textom migrácie, takže sa nemôžu potichu rozísť.

| Kľúč | Obsah (testovacie hodnoty) | Význam |
|---|---|---|
| `professions` | `coach` Rookie, `mechanic` Amateur, `physiotherapist` Continental, `sports_director` Continental, `doctor` Pro; `baseSalary` 100 pre všetky | od ktorej ligy je profesia dostupná (Elite = všetky) a základný týždenný plat |
| `experience` | `weeklyGain` 2, `max` 100 | body skúseností za celý herný týždeň a strop |
| `salary` | `exponentDivisor` 25, `periodGrowth` 1,15, `periodWeeks` 10, `maxPeriods` 2000, `cap` 9007199254740991 | vzorec platu a ochrana pred pretečením |
| `offers` | `perProfession` 3, `clubSeasonWeeks` 10, `maxByClubSeason` [20,40,60,80,100] | počet ponúk a maximum skúseností podľa veku klubu |
| `distribution` | 6 pásiem s váhami 45 / 27 / 16 / 8,5 / 2,5 / 1 | pravdepodobnosť rozsahov skúseností novej ponuky |
| `bonuses` | `neutral: 1.0` pre každú profesiu | budúce krivky bonusov (zatiaľ neutrálne) |

## Vzorec platu
`weeklySalary = round(baseSalary × 2^(skúsenosti / 25) × 1,15^bloky)`
- **bloky** = dokončené desaťtýždňové obdobia PO týždni, v ktorom zamestnanec dosiahol 100 %. Týždeň dosiahnutia 100 % sa do prvého bloku nepočíta. Kto nastúpil už so 100 %, počíta od nástupu (od prvého celého herného týždňa po nástupe).
- Výpočet beží v `numeric`; počet blokov je ohraničený a výsledok orezaný na 9 007 199 254 740 991 (bezpečné celé číslo v JavaScripte). Plat nemá žiadny herný strop pod touto technickou hranicou.
- Celé eurá, ako v zadaní (nie centy).

Overenie podľa zadania (základ 100 €): 10 % → 132, 20 % → 174, 40 % → 303, 60 % → 528, 80 % → 919, 100 % → 1 600; po 1 až 5 blokoch 1 840, 2 116, 2 433, 2 798, 3 218. Všetko je v testoch `staff.test.sh` aj `formulas.test.ts`.

## Skúsenosti
Skúsenosti a plat sa NEUKLADAJÚ. Ukladá sa iba presný čas nástupu (`hired_at`), čas ukončenia (`ended_at`), dôvod (`end_reason`) a počiatočné skúsenosti (`start_experience`). Zvyšok sa vypočíta z herného týždňa (pondelok 00:00 UTC, existujúci kalendár). Preto neaktivita manažéra nevyžaduje žiadne dobiehanie a nič sa nedá spracovať dvakrát. Ukončená kariéra je zamrznutá k času ukončenia.

## Ako zmeniť hodnotu (len v testovacej databáze, po vašom schválení)
Príklad: základný plat trénera 120 €, ostatné nezmenené.
```sql
update public.staff_config
   set value = jsonb_set(value, '{coach,baseSalary}', '120')
 where key = 'professions';
```
Po zmene aktualizuj aj `config.ts` (inak zlyhá test `formulas.test.ts` a to je zámer) a spusti `staff.test.sh`. Zmena sa prejaví okamžite na všetkých nezamestnaných aj zamestnaných (plat sa počíta z konfigurácie v čase zobrazenia). Existujúce ponuky svoje skúsenosti nemenia (sú nemenné).

## Distribúcia skúseností ponúk
Pásmo má váhu, vnútri je rozdelenie rovnomerné. Pásmo preťaté maximom sezóny klubu si zachová hustotu (podmienené rozdelenie). Pravdepodobnosti podľa veku klubu sú v `SIMULACIA_PERSONALU.md` (analyticky aj simuláciou 200 000 ponúk). Rozsah 90–100 % je 1,0 % na ponuku (až od 5. sezóny klubu), vyššie rozsahy v sezónach 1 až 4 neexistujú.

## Bonusy: stav a budúce napojenie
- `staff_bonus(manager, profession, at)` vracia vždy 1,00 (neutrálne) a je **len pre server** (klient ho nemôže zavolať ani cez priame databázové API, testované).
- Nič v tréningu, akadémii (trénerský koeficient akadémie ostáva 1,00) ani v závodnom engine ho nepoužíva. Bez zamestnanca platí základná účinnosť rovnako ako dnes.
- Presné hodnoty bonusov klient nikdy nedostane. Manažér vidí iba skúsenosti.
- **Pravidlo pre budúce zapojenie:** bonus sa musí vyhodnotiť pre herný týždeň, na ktorý sa vzťahuje, podľa intervalu zamestnania (`hired_at` až `ended_at`) a skúseností v tom týždni. Preto má funkcia argument `at`. Nový zamestnanec tak nikdy nezíska bonus spätne (za týždne pred nástupom) a prepustený už po konci kariéry žiadny nedáva.
- Tréner je jeden spoločný pre hlavného jazdca aj akadémiu (nevzniká samostatný personál akadémie).
- Krivky podľa profesie sa dopĺňajú do `bonuses` (napr. `{"curve": [[1,1.00],[100,1.10]]}`); funkcia `staff_bonus` sa potom upraví v jednej migrácii a pokryje ju nový test.
