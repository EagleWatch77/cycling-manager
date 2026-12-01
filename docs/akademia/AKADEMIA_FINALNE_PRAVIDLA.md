> **Poznámka 2026-11-30:** odhaľovanie skupín atribútov je podľa skutočných dní v akadémii (70/140/210), nie podľa herných týždňov; tréning a doťahovanie podľa `AKADEMIA_IMPLEMENTACIA_REPORT.md`.

# Mládežnícka akadémia — finálne pravidlá (stav po zadaní z 30. 11. 2026)

**Stav:** zhrnutie pravidiel zo zadania „Implementácia mládežníckej akadémie". Pri konflikte majú prednosť pravidlá zo zadania pred `AKADEMIA_NAVRH_A_SIMULACIA.md` a `AKADEMIA_SIMULACIA_V2.md`. Nič v tomto dokumente nie je nasadené.

**Označenia:** **[ZADANIE]** schválené v zadaní · **[TESTOVACIE]** hodnota zo simulácie, nie finálna produkčná · **[OTVORENÉ]** čaká na rozhodnutie (viď `AKADEMIA_IMPLEMENTACNY_PLAN.md`, kap. 4) · **[BLOKOVANÉ]** čaká na ekonomiku/zmluvy/personál.

## 1. Akadémie podľa ligy [ZADANIE]
| Liga | Typ | Max. účinná úroveň zázemia |
|---|---|---:|
| Rookie | bez akadémie | 3 |
| Amateur | U23 | 6 |
| Continental | U19 | 9 |
| Pro | U19 | 12 |
| Elite | U19 | 15 |

- Jedna akadémia na manažéra, kapacita 3 aktívni juniori (spolu U19 aj U23).
- Pri zmene ligy juniori ostávajú do prirodzeného odchodu, noví kandidáti sa generujú podľa aktuálnej ligy. V Rookie noví kandidáti neprichádzajú.
- Účinná úroveň = min(vybudovaná, ligový strop). Zostup nezmaže vybudované úrovne.

## 2. Zázemie 1–15 [ZADANIE]
- Migrácia ×3 (1→3, 2→6, 3→9, 4→12, 5→15), jednorazová, idempotentná. Noví manažéri a nová akadémia začínajú na 1.
- Účinky ostatných budov sa automaticky nenásobia. Ako sa existujúce účinky namapujú na novú stupnicu: **[OTVORENÉ] O-A1**.

## 3. Kandidáti [ZADANIE]
- 1 kandidát týždenne, nedeľa 00:00 Europe/Bratislava (rovnaká hranica ako sponzori), platnosť 7 dní, nehromadia sa.
- Prijať alebo odmietnuť; plná akadémia = najprv uvoľniť miesto. Bez finančného účinku.
- Generovanie na serveri s bezpečnou náhodnosťou, idempotentné, max. 1 ponuka na manažéra a týždeň. Spôsob generovania: **[OTVORENÉ] O-A2**.

## 4. Vek, štartové OVR, potenciál [ZADANIE, TESTOVACIE hodnoty, centrálna konfigurácia]
| U19 vek | OVR | Pravd. | U23 vek | OVR | Pravd. |
|---:|---:|---:|---:|---:|---:|
| 17 | 40–50 | 50 % | 19 | 45–55 | 30 % |
| 18 | 47–57 | 30 % | 20 | 47–57 | 25 % |
| 19 | 54–64 | 20 % | 21 | 49–59 | 20 % |
| | | | 22 | 51–61 | 15 % |
| | | | 23 | 53–63 | 10 % |

Potenciál (rovnaký pre U19 aj U23, nezávisí od úrovne akadémie): 1★ 1–39 (35 %), 2★ 40–59 (45 %), 3★ 60–74 (14 %), 4★ 75–87 (4,5 %), 5★ 88–100 (1,5 %). OVR sa počíta existujúcim F4 výpočtom, nie samostatným.

## 5. Tréning [ZADANIE; koeficienty TESTOVACIE]
- Automatický, všeobecný, bez výberu plánu/intenzity. Existujúci Development V2 a jeho spoločné jadro; plán = prirodzená predispozícia jazdca (skrytá).
- 10 tréningov za sezónu (každý herný týždeň vrátane pretekových), kapacita 75 %, bonus akadémie 0–20 %, bonus trénera podľa schopností, bonus tréningového centra žiadny. OVR sa prepočíta po každom tréningu.
- Bonus akadémie podľa účinnej úrovne: 1→0 %, 2→2 %, 3→4 %, 4→6 %, 5→8 %, 6→10 %, 7→12 %, 8→13 %, 9→14 %, 10→15 %, 11→16 %, 12→17 %, 13→18 %, 14→19 %, 15→20 %. Úroveň akadémie nemení nič iné než efektivitu tréningu.
- Tréner: jeden spoločný pre hlavného jazdca aj akadémiu; zatiaľ iba rozhranie. Testovacie koeficienty slabý 0,85 / priemerný 1,00 / výborný 1,20. Produkčná hodnota bez systému personálu: **[OTVORENÉ] O-A8**.
- Taktika a skúsenosti nemajú tréning; skúsenosti rastú z Tour.

## 6. Odhaľovanie [ZADANIE]
Pri prijatí vek a OVR · po 10 týždňoch Výkon · po 20 týždňoch Technika a Taktika · po 30 týždňoch Rozvoj (iba odhady, nie presné skryté hodnoty). Počíta sa skutočný pobyt v týždňoch. Skryté hodnoty nikdy nejdú na klienta.

## 7. Juniorské preteky [ZADANIE; vzorec výsledkov nie je schválený]
- Naviazané na kalendár hlavného tímu; kategórie U19 a U23; juniori sa prihlásia automaticky spolu s hlavným jazdcom na Tour.
- Len skutoční juniori, bez počítačových jazdcov, bez minima; bez účastníkov sa nekoná. Jednoduchý serverový výpočet (atribúty, profil etapy, predispozícia, náhodnosť). Bez peňazí, bodov a plnenia cieľov sponzorov.
- Skúsenosti: dokončená Tour +2, nedokončená +1, bez účasti 0 [TESTOVACIE]. Stav „nedokončil" sa pripraví, mechanizmus odstúpení sa nevymýšľa.

## 8. Odchod, nástupca, trh
- U19 odchádza pri prechode na 20 rokov, U23 pri prechode na 24 rokov; existujúce starnutie na konci sezóny; prechod na trh bez pokuty.
- Nástupca hlavného jazdca: max. 1, bez poplatku, môže zostať 1 rok nad limitom, ale nepreteká. Automatická výmena sa **neaktivuje**, kým neexistuje použiteľný systém zmlúv **[BLOKOVANÉ]**.
- Prepustenie: okamžité, bez príjmu a pokuty. Predaj na trh: 3 týždne, cena podľa veku a OVR, pokuta pri neúspechu **[BLOKOVANÉ — ekonomika]**.

## 9. Financie [BLOKOVANÉ]
Žiadne ceny stavby/vylepšení, prevádzkové náklady, platy trénerov, prestupové ceny ani pokuty. Funkcie s finančným vyrovnaním ostanú vypnuté.

## 10. Bezpečnosť
Samostatný feature flag, v produkcii predvolene vypnutý. Skryté hodnoty mimo klienta, serverové mutácie, atómové transakcie, idempotentné udalosti (viď plán, kap. 6).
