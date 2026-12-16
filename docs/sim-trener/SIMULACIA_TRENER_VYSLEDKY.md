# Simulácia vplyvu trénera na rozvoj jazdcov (2026-12-16)

**Stav:** iba experiment mimo hry. Do hry, databázy ani migrácií sa nič nezapísalo; nič sa neaktivovalo, nepushlo ani nenasadilo. O definitívnom bonuse rozhodneš až po prečítaní.
**Úplné tabuľky (82):** `docs/sim-trener/tabulky.md`. Súhrnné čísla: `results.json`. Grafy: `graf1`–`graf4`. Kód: `tools/sim-trener/` (`sim.ts`, `trainer-stats.ts`, `analyze.py`).

## 0. Zhrnutie a odporúčanie

1. **Odporúčam maximálny bonus 20 %** (prijateľné okno 20–25 %). Nad 30 % bonus už zreteľne a nerovnomerne zrýchľuje práve tých najlepších jazdcov (kap. 5), čo je presne opak toho, čo hra potrebuje chrániť.
2. **Bonus pôsobí takmer lineárne a rovnako na všetkých:** každých +10 percentuálnych bodov max. bonusu pridá priemernému jazdcovi približne **+1,0 OVR** na maximum kariéry (dlhodobý tréner; 20 % → +2,0, 30 % → +2,9, 50 % → +4,6). To je 1–3 % z výsledného OVR: bonus je **jemné ladenie, nie zásadná páka**. Na porovnanie: tréningové centrum 1 → 3 pridá 0,8 OVR a akadémia úrovne 15 (+20 %) pridá juniorovi +2,4 OVR pri odchode.
3. **Skúsenosti trénera sa naplnia za ~4,5 sezóny** (+2 body za týždeň = +20 za sezónu). Dlhodobo zamestnaný tréner dosiahne 100 % v 5. klubovej sezóne a odvtedy platí plný max. bonus. **Pravidelná výmena za kvalitnejšieho trénera prakticky nič nepridá** (+0,01 až +0,1 OVR oproti dlhodobému): trh je limitovaný vekom klubu (20/40/60/80/100 %) a po 5. sezóne sú aj tak všetci na 100 %. Dôležitý rozdiel je len medzi „bez trénera“ a „s trénerom“. Zamestnaný tréner má za celú kariéru priemerne ~80 % plného bonusu, lebo prvé 4 sezóny rastie.
4. **Hlavné riziko nie je priemerný jazdec, ale výnimočný talent v dobrom zázemí** (kap. 5): pri Potenciáli ≥ 88, tréningovom centre 5 a max. bonuse 50 % (dlhodobý tréner) má **36 % jazdcov fyzický atribút ≥ 190 už vo veku 23** (bez trénera 7 %; pri treneri od prvého týždňa na 100 % až 50 %) a **55 % dosiahne OVR ≥ 180** (bez trénera 8 %). Pri 20 % to je 18 % a 26 %, pri 30 % 24 % a 36 %.
5. **Dôležitý nález mimo zadania:** v hre dnes **neexistuje rast Skúseností ani Taktiky** (ani z pretekov), takže bez neho nedosiahne nikto ani OVR 140 (kap. 1.2). Simulácia preto beží v dvoch režimoch (PROD a EXP) a to musíš pri čítaní vedieť rozlíšiť.

## 1. Čo je skutočné a čo nie je

### 1.1 Naozaj použité (importované z kódu hry, žiadny náhradný model)
| Prvok | Zdroj v hre |
|---|---|
| Týždenný tréning (rozpočet 93,72, podiely plánov, trénovateľnosť, profesionalita, vekový faktor, mäkký strop z Potenciálu, vlohy, technika max +4 týždenne, akumulátor 12) | `training/development/core.ts` `weeklyTraining()` |
| Starnutie a pokles s vekom (nástup 29–32 podľa Vitality, ročná strata, rýchlejší pokles šprintu a akcelerácie), obnova energie na začiatku sezóny | `core.ts` `seasonStart()` |
| Energia, únava, pripravenosť, účinnosť (prísna tabuľka), regenerácia | `core.ts` + `DEV_CONFIG` |
| OVR | `rider/score.ts` `overallRating()` (C-083, F4) |
| Jazdci: potenciál z pásiem (35/45/14/4,5/1,2/0,3 %), trénovateľnosť, profesionalita, regenerácia, vitalita, 7 typov, vlohy | `initialMarket.ts` + `launchMarket.ts` (generátor štartovného trhu: OVR 69–75, vek 17–20) |
| Tréningové centrum (1,15 / 1,10 / 1,05 / 1,03 podľa vekového pásma a stupňa 2/3/4/5; len fyzické atribúty) | `facilities/config.ts` |
| Akadémia: okná veku a OVR pri vstupe, odchod 20 / 24 rokov, bonus úrovní 0–20 %, základný režim 75 %, pripravenosť 100, bez tréningového centra, +2 Skúsenosti za dokončenú Tour | `academy/config.ts` |
| Tréner: skúsenosti 1–100, +2 za týždeň, rozdelenie ponúk, max. trhu 20/40/60/80/100 % podľa klubovej sezóny, 3 ponuky | `staff/config.ts` |

Simulácia používa pre všetky varianty **tých istých 10 000 jazdcov a rovnaké semená** (tréning je deterministický, rozdiely medzi variantmi sú preto čisto z bonusu; ponuky trénerov sú tiež rovnaké pre každého manažéra vo všetkých variantoch).

### 1.2 Čo v hre ešte NIE JE (a ako som to ošetril)
| Chýba | Dôsledok | Čo som urobil |
|---|---|---|
| **Bonus trénera vôbec** (`staff_bonus` je neutrálny 1,00, personál je vypnutý) | miesto pôsobenia neexistuje | **PREDPOKLAD:** bonus = max. bonus × skúsenosti/100, lineárne, násobí týždenný rozpočet progresu (fyzika aj technika), rovnako ako bonus akadémie v `trainingParity.cli.ts`; s tréningovým centrom a bonusom akadémie sa násobí. Existujúci testovací koeficient `TRAINER_COEFFICIENT` (0,85/1,0/1,2) v akadémii sa nepoužil (nahradený novým bonusom). |
| **Rast Skúseností a Taktiky z pretekov** (v hre tieto atribúty nerastú; juniori majú len +2 Skúsenosti za Tour) | OVR = 0,6·V + 0,15·najlepšia taktika + 0,10·najlepšia technika + 0,15·Skúsenosti. Bez rastu je strop ~140 a nikto nepresiahne OVR ~140 | **Dva režimy.** **PROD** = presne to, čo hra dnes robí (Skúsenosti a Taktika zostávajú na štarte, pri akadémii +6 za sezónu). **EXP** = pridaný odhadovaný rast z pretekov podľa **F4 kandidáta B (×1,5)** s jeho pomocnými funkciami; liga Pro (3 Tour × 5 etáp), účasť 100 %. Nezávisí od trénera. EXP nie je schválená mechanika, slúži len na to, aby sa hodnoty OVR 100–180 dali vôbec porovnať. Overenie: EXP bez trénera dáva medián maxima kariéry 140, 160+ u 8,1 %, 180+ u 0,15 %; pôvodná F4 simulácia (iná implementácia) mala 137, 5,9 %, 0,26 %. Rád veľkosti sedí. |
| **Záťaž z pretekov** (únava z etáp) | tréning by mal byť v týždni po Tour menej účinný | nezohľadnená, v hre nie je |
| **Dĺžka kariéry / odchod do dôchodku** | hra jazdca nikdy neukončí | simulované do veku **38**; „koniec výkonnostnej kariéry“ = pokles po 29–32 do 38 |
| **Postup a zostup líg, výsledkové ceny** | zázemie a súťaž sa menia | liga a tréningové centrum fixné (stupne 1, 3, 5 naprieč celou kariérou) |
| **Pokles zmiernený tréningovým centrom 5 (−15 %)** | v kóde len konštanta, nikde nezapojená | nepoužité (ako v hre) |
| **Prechod juniora z akadémie na trh / do hlavného tímu** (stav `awaiting_market`) | neviem, kde jazdec skončí | **PREDPOKLAD:** po odchode (po sezóne s vekom 19 resp. 23) pokračuje v tíme toho istého manažéra ako hlavný jazdec (tréning v nepárnych týždňoch, TC 3, rovnaký tréner) |
| **Ceny a mzdy trénera** | náklad vyššieho bonusu | nesimulované (kap. 6) |

### 1.3 Ďalšie predpoklady
- **Hlavný jazdec:** tréningové týždne = nepárne (1, 3, 5, 7, 9), čiže **5 spracovaných týždňov za sezónu** (platný kalendár V2); plán = prirodzený typ jazdca; režim „plný“ ak pripravenosť ≥ 60, inak „základný“. Manažér nastaví plán každý týždeň.
- **Akadémia:** všetkých 10 týždňov, základný režim, pripravenosť 100, bez tréningového centra; 3 dokončené Tour za sezónu (+6 Skúseností, TESTOVACIE pravidlo). Kandidáti: veková štruktúra a okná OVR z `AGE_WINDOWS`, vygenerovaní generátorom štartovného trhu (predpoklad: SQL generátor akadémie je s ním zhodný, ako tvrdí konfigurácia; v tejto simulácii som SQL generátor nespúšťal).
- **Klubový vek:** hlavný jazdec začína v 1. klubovej sezóne (max. trh trénera 20 %); akadémia sa začína v **3. klubovej sezóne** (odomkne sa až v Amateur/Continental).
- **Tréner:** najatý na začiatku klubovej sezóny, najlepšia z 3 ponúk, +2 skúsenosti za každý celý týždeň (aj pretekový). **Dlhodobý** = najatý v 1. sezóne a nikdy nevymenený. **Výmena** = na začiatku každej sezóny sa najme lepšia ponuka, ak je lepšia než súčasný tréner. **Stále 100 %** = teoretická horná hranica (maximálny bonus od prvého týždňa). Skúsenosti sa bežne nezačínajú nad 1 a plne rastú len podľa pravidiel.
- **Úrovne zázemia:** hlavný jazdec TC stupeň 1 / 3 / 5 (stupne efektu, nie úrovne 1–15); akadémia úroveň 1 (0 %), 8 (13 %), 15 (20 %).

## 2. Skutočný vývoj trénera (schválené pravidlá)

Priemer 10 000 manažérov (najlepšia z 3 ponúk, maximum trhu podľa klubovej sezóny):

| Klubová sezóna | Dlhodobý: skúsenosti 1. týždeň → 10. týždeň | na 100 % | Výmeny: 1. → 10. týždeň |
|---|---|---|---|
| 1 | 15,6 → 33,6 | 0 % | 15,6 → 33,6 |
| 2 | 35,6 → 53,6 | 0 % | 36,5 → 54,5 |
| 3 | 55,6 → 73,6 | 0 % | 56,9 → 74,9 |
| 4 | 75,6 → 93,6 | 0 % | 77,0 → 95,0 |
| 5 a ďalej | 95,6 → 100 | 100 % | 97,1 → 100 |

**Vplyv na hru:** manažér s trénerom od začiatku má v 1. sezóne ~25 % max. bonusu, v 3. ~65 %, od 5. sezóny 100 %. Rozdiel medzi dlhodobým trénerom a stále najlepším je preto v prírastku OVR ~20 % (napr. pri 30 %: +2,9 vs +3,7). Manažér bez trénera: 0.

## 3. Hlavný jazdec (10 000 jazdcov na variant, vek 17–20 → 38; TC stupeň 3)

### 3.1 Maximálne OVR kariéry, dlhodobo zamestnaný tréner (odporúčaný hlavný scenár)

**PROD (iba čo hra dnes implementuje):**
| Max. bonus | Priemer | Medián | P10 | P90 | P95 | P99 | Max | Δ vs bez trénera |
|---|---|---|---|---|---|---|---|---|
| 0 % | 94,8 | 93 | 83 | 110 | 116 | 126 | 135 | – |
| 10 % | 95,9 | 94 | 84 | 111 | 118 | 128 | 136 | +1,04 |
| 20 % | 96,8 | 95 | 85 | 113 | 119 | 129 | 138 | +2,01 |
| 25 % | 97,3 | 95 | 85 | 113 | 120 | 130 | 139 | +2,47 |
| 30 % | 97,8 | 96 | 86 | 114 | 120 | 131 | 139 | +2,92 |
| 40 % | 98,6 | 96 | 87 | 115 | 121 | 132 | 139 | +3,77 |
| 50 % | 99,4 | 97 | 87 | 115 | 122 | 133 | 140 | +4,56 |

**EXP (s odhadovaným rastom Skúseností a Taktiky):**
| Max. bonus | Priemer | Medián | P10 | P90 | P95 | P99 | Max | Δ vs bez trénera |
|---|---|---|---|---|---|---|---|---|
| 0 % | 141,6 | 140 | 130 | 157 | 163 | 174 | 183 | – |
| 10 % | 142,7 | 141 | 130 | 159 | 165 | 176 | 184 | +1,05 |
| 20 % | 143,7 | 142 | 131 | 160 | 166 | 177 | 184 | +2,03 |
| 25 % | 144,1 | 142 | 132 | 160 | 167 | 178 | 185 | +2,48 |
| 30 % | 144,6 | 143 | 132 | 161 | 167 | 179 | 185 | +2,93 |
| 40 % | 145,4 | 143 | 133 | 162 | 169 | 179 | 186 | +3,78 |
| 50 % | 146,2 | 144 | 133 | 163 | 170 | 180 | 186 | +4,57 |

Scenár „pravidelná výmena“ je od dlhodobého rozdielny o ≤ 0,1 OVR; scenár „stále 100 %“ (horná hranica) je o ~25 % vyšší (napr. 30 %: +3,66). Všetky tri sú v `tabulky.md`.

### 3.2 Priemerné OVR podľa veku (EXP; hodnoty pre „tréner stále 100 %“ = horná hranica; dlhodobý tréner dosahuje v priemere ~80 % z uvedeného prírastku, tabuľky 11–14 v `tabulky.md`)
| Max. bonus | 17 | 19 | 21 | 23 | 25 | 27 | 29 | 31 | 33 | 35 | 38 |
|---|---|---|---|---|---|---|---|---|---|---|---|
| 0 % | 80,1 | 88,6 | 99,9 | 114,0 | 126,2 | 135,1 | 139,8 | 141,3 | 140,8 | 138,9 | 134,3 |
| 20 % | 80,8 | 89,8 | 101,8 | 116,4 | 128,8 | 137,7 | 142,4 | 143,9 | 143,2 | 141,2 | 136,5 |
| 30 % | 81,1 | 90,4 | 102,7 | 117,6 | 130,0 | 139,0 | 143,6 | 145,0 | 144,3 | 142,3 | 137,5 |
| 50 % | 81,9 | 91,6 | 104,4 | 119,8 | 132,4 | 141,3 | 145,8 | 147,1 | 146,3 | 144,2 | 139,3 |

Priemerné OVR podľa kategórií 17–19 / 20–23 / 24–27 / 28–31 / 32–35 / 36–38 (EXP, 0 % → 30 % → 50 % stále): 85,7 / 103,4 / 128,2 / 140,0 / 140,2 / 135,9 → 87,4 / 106,3 / 132,0 / 143,8 / 143,7 / 139,2 → 88,4 / 108,1 / 134,3 / 146,0 / 145,7 / 141,0. Ostatné kategórie a PROD hodnoty: `tabulky.md`.

### 3.3 Vek výkonnostného vrcholu a podiel jazdcov nad prahmi (kedykoľvek v kariére; dlhodobý tréner)
| Max. bonus | Vek vrcholu PROD / EXP | PROD ≥100 | PROD ≥120 | EXP ≥140 | EXP ≥160 | EXP ≥180 |
|---|---|---|---|---|---|---|
| 0 % | 29,93 / 30,52 | 27,1 % | 3,2 % | 50,6 % | 8,05 % | 0,15 % |
| 10 % | 29,94 / 30,52 | 30,2 % | 4,0 % | 54,7 % | 9,3 % | 0,28 % |
| 20 % | 29,93 / 30,51 | 32,9 % | 4,7 % | 58,8 % | 10,3 % | 0,47 % |
| 30 % | 29,91 / 30,48 | 35,8 % | 5,4 % | 62,2 % | 11,3 % | 0,71 % |
| 50 % | 29,80 / 30,38 | 41,5 % | 6,7 % | 69,1 % | 13,0 % | 1,21 % |

Vrchol sa posúva najviac o 0,15 roka. OVR 80 dosiahne takmer každý. V PROD prahy 140, 160 a 180 **nedosiahne prakticky nikto** (≤ 0,01 %; strop ~135–140). Všetky prahy 80–180 pre všetky varianty a obidva scenáre sú v `tabulky.md` (tabuľky 15–18).

### 3.4 Vývoj atribútov
Tréner zrýchľuje rast všetkých trénovaných atribútov rovnomerne; nemení ich strop (ten určuje Potenciál a vlohy). Priemer všetkých jazdcov, hlavný jazdec TC 3, tréner stále 100 %:

| Atribút (vek 25) | bez trénera | 30 % | 50 % |
|---|---|---|---|
| Stúpanie | 86,7 | 89,6 | 91,4 |
| Rovina | 106,1 | 110,3 | 112,9 |
| Vytrvalosť | 107,8 | 112,3 | 115,2 |
| Zjazd | 83,6 | 89,0 | 92,5 |
| Ovládanie bicykla | 80,4 | 84,8 | 87,7 |

Technika rastie počas celej kariéry (aj po 30. roku, lebo je ďalej od stropu), fyzické atribúty po 30. roku klesajú; to je pôvodný dizajn modelu, nie dôsledok trénera. Všetky atribúty vo veku 20/25/30/35: `tabulky.md` (tabuľka 19). Skúsenosti a Taktika od trénera nezávisia.

### 3.5 Tréningové centrum
Priemerné maximum kariéry (EXP): bez trénera TC1 140,8 / TC3 141,6 / TC5 141,7; s 30 % dlhodobým trénerom 143,6 / 144,6 / 144,6. Tréner a centrum sa sčítajú bez prekvapení (rozdiel je malý a stabilný). TC 5 oproti TC 3 takmer nič nepridá pre priemer (vekové pásma 28+ trénujú málo), prináša ale rozdiel pri výnimočných talentoch (kap. 5).

## 4. Akadémia (10 000 juniorov U19 a 10 000 U23 na variant)

### 4.1 OVR pri odchode a následná kariéra (dlhodobý tréner, akadémia úroveň 1 / úroveň 15)
**U19 (vstup 17–19, odchod po sezóne s vekom 19):**
| Max. bonus | OVR pri odchode, ak. 1 | Δ | OVR pri odchode, ak. 15 | Δ | Ø max. OVR kariéry PROD / EXP (ak. 15) |
|---|---|---|---|---|---|
| 0 % | 65,6 (medián 66, P99 76, max 81) | – | 68,0 (P99 80, max 87) | – | 88,2 / 134,4 |
| 10 % | 66,5 | +0,98 | 69,1 | +1,10 | 89,8 / 136,1 |
| 20 % | 67,5 | +1,95 | 70,2 | +2,17 | 91,4 / 137,6 |
| 30 % | 68,4 | +2,88 | 71,2 | +3,20 | 92,9 / 139,0 |
| 50 % | 70,2 | +4,67 | 73,2 (P99 92, max 100) | +5,16 | 95,6 / 141,5 |

**U23 (vstup 19–23, odchod po sezóne s vekom 23), akadémia úroveň 1:** OVR pri odchode bez trénera 73,2 (P10 64, P90 84, P95 87, P99 92, max 103); +1,15 / +2,25 / +3,31 / +5,30 (10 / 20 / 30 / 50 %, dlhodobý tréner). Úroveň 15: 75,9 → 77,1 / 78,3 / 79,5 / 81,7 (+1,25 / +2,44 / +3,60 / +5,77).

**Následný rozvoj:** rozdiel z akadémie sa nestráca, ale ani nenarastá (U19, EXP, ak. 1: bez trénera 65,6 → +5 rokov 103,7 → +12 rokov 132,7; s 30 % stále 69,2 → 108,9 → 137,5; rozdiel +3,6 → +5,2 → +4,8). Úplné tabuľky vrátane P10–P99, rokov po odchode a kombinácie s úrovňou 8: `tabulky.md` (tabuľky 32–37).

### 4.2 Zaujímavé súvislosti
- **Bonus trénera a bonus akadémie sa násobia:** juniorov U19 s akadémiou 15 a 30 % trénerom (stále 100 %) vedie k +56 % progresu (1,20 × 1,30). OVR pri odchode 72,0 oproti 65,6 bez oboch (+6,4).
- **Juniori v akadémii trénujú rýchlejšie než hlavný jazdec:** 10 týždňov × 75 % = 7,5 „plných týždňov“ za sezónu proti 5 plným týždňom hlavného jazdca. Pri rovnakom bonuse trénera tak tréner prináša v akadémii väčší absolútny prírastok na jednotku času. Toto nebolo predmetom zadania, len na vedomie (`TRAINING.capacity`, kalendár V2).
- U23 odchádzajú starší (výška OVR vyššia už pri vstupe), ale s menším zvyškom kariéry: ich priemerné maximum kariéry je nižšie (EXP ~126 vs ~134 u U19).

## 5. Kontrola rýchlosti rastu, elity a predčasných maxím

### 5.1 Priemerný jazdec: bez problému
| Max. bonus (dlhodobý) | Medián veku 1. dosiahnutia PROD ≥ 100 (podiel jazdcov) | EXP ≥ 160 | EXP ≥ 180 | Vek vrcholu EXP |
|---|---|---|---|---|
| 0 % | 25 (27 %) | 8,1 % | 0,15 % | 30,5 |
| 20 % | 25 (33 %) | 10,3 % | 0,47 % | 30,5 |
| 30 % | 25 (36 %) | 11,3 % | 0,71 % | 30,5 |
| 50 % | 24 (42 %) | 13,0 % | 1,21 % | 30,4 |

Rast nie je „príliš rýchly“ v zmysle skrátenia kariéry: vrchol sa nemení a priemerný jazdec vo veku 23 má pri 30 % o 2–3 OVR viac (EXP 114 → ~116,5 pri dlhodobom, 117,6 pri stále 100 %). Najvýraznejšie sa mení **vzácnosť** vysokých prahov: OVR ≥ 180 sa pri 20 % zhruba strojnásobí (0,15 → 0,47 %) a pri 50 % osemnásobí (1,21 %), hoci absolútne zostáva menej než 1,5 % jazdcov. F4 mal ako cieľ ~0,26 %: pri 10 % je 0,28 %, pri 20 % 0,47 %, pri 30 % 0,71 %.

### 5.2 Výnimočné talenty (Potenciál ≥ 88; 10 000 simulovaných jazdcov, TC 5, EXP, dlhodobý tréner)
| Scenár | Priemer max. OVR | Medián | OVR ≥ 170 | OVR ≥ 180 | atribút ≥ 190 vo veku 23 | atribút ≥ 190 vo veku 26 | atribút = 200 vo veku 30 |
|---|---|---|---|---|---|---|---|
| bez trénera, TC 1 | 170,6 | 172 | 62,6 % | 4,1 % | 1,7 % | 27,9 % | 54,2 % |
| bez trénera, TC 5 | 172,7 | 174 | 75,6 % | 8,4 % | 7,1 % | 46,9 % | 70,1 % |
| 10 % | 174,6 | 176 | 85,0 % | 16,2 % | 12,7 % | 58,6 % | 79,1 % |
| 20 % | 176,1 | 177 | 90,5 % | 26,0 % | 18,3 % | 68,2 % | 85,0 % |
| 30 % | 177,4 | 178 | 94,0 % | 36,3 % | 24,4 % | 76,1 % | 89,3 % |
| 50 % | 179,2 | 180 | 97,2 % | 54,6 % | 36,2 % | 87,2 % | 94,5 % |

Najvyššie dosiahnuté OVR: 184 bez trénera, 188 pri 50 %. OVR ≥ 190 nedosiahne **nikto** v žiadnom variante (v PROD ani 145). Ak je tréner od prvého týždňa na 100 % (horná hranica), je pri 30 % podiel atribútu ≥ 190 vo veku 23 33 % a pri 50 % až 50 %.

**Najlepší tréner + najlepšie zázemie + výnimočný talent (Pot ≥ 88 a Trénovateľnosť ≥ 80, N = 764; EXP, OVR ≥ 180):** bez trénera a TC 1 21,5 % jazdcov; TC 5 bez trénera 34,7 %; TC 5 + 20 % trénera (dlhodobý) **63,7 %**; + 30 % **73,4 %**; + 50 % **85,7 %** (pri stále 100 %: 77,9 % a 89,8 % pre 30 a 50 %). Pri kombinácii všetkých troch faktorov sa elitná úroveň zo „zriedkavej“ stáva „štandardom“ pre takýchto jazdcov. Takýchto jazdcov je v populácii ~0,8 %, ale sú to presne tí, ktorých hráči aktívne hľadajú (skauting, akadémia). Zázemie aj tréner tu majú rozhodujúci vplyv, nie len „jemné ladenie“.

### 5.3 Predčasné dosahovanie maximálnych atribútov
Všetci jazdci, dlhodobý tréner, TC 3: fyzický atribút ≥ 190 vo veku 23: 0,17 % (bez) → 0,54 % (20 %) → 0,76 % (30 %) → 1,22 % (50 %); vo veku 30: 3,3 % → 4,2 % → 4,6 % → 5,2 %. Hodnota 200 vo veku 30: 1,7 % → 2,4 % → 2,7 % → 3,1 %. Žiadny variant nerobí zo „strednej“ populácie elitu. Výnimočné talenty (kap. 5.2): pri bonuse 50 % má 36 % atribút ≥ 190 vo veku 23 a 94,5 % atribút 200 vo veku 30 (bez trénera 7 % a 70 %); strop je však daný Potenciálom, bonus ho len dosiahne skôr.

### 5.4 Rozdiely medzi slabými, priemernými a výnimočnými talentmi (tréner stále 100 %; prírastok max. OVR vs bez trénera, TC 3)
| Potenciál | N | bez | +10 % | +20 % | +30 % | +50 % |
|---|---|---|---|---|---|---|
| Slabý (< 40) | 3 521 | 85,7 (PROD) | +1,24 | +2,44 | +3,59 | +5,78 |
| Nižší priemer (40–59) | 4 534 | 94,8 | +1,21 | +2,36 | +3,46 | +5,50 |
| Vyšší priemer (60–74) | 1 392 | 107,7 | +1,42 | +2,72 | +3,91 | +6,02 |
| Dobrý (75–87) | 411 | 118,7 | +2,01 | +3,67 | +5,04 | +7,33 |
| Výnimočný (≥ 88) | 142 | 125,6 | +2,20 | +3,82 | +5,21 | +7,17 |

Tréner pomáha **o 40–60 % viac dobrým a výnimočným talentom** než slabým (pri 20 % +3,7 a +3,8 oproti +2,4), lebo slabý talent naráža na nízky strop Potenciálu a vyšší progres sa k nemu nedostane. Typy jazdcov (Vrchár, Šprintér, …) sa prakticky nelíšia (+3,56 až +3,76 pri 30 %); trénovateľnosť zosilňuje efekt len mierne (`tabulky.md`).

## 6. Odporúčanie a vplyv na vyváženosť

| Bonus | Priemerný jazdec | Elita (Pot ≥ 88, TC 5) | Verdikt |
|---|---|---|---|
| 10 % | +1,0 OVR (≈ 1 %) | OVR ≥ 180: 8 → 16 % | takmer nepostrehnuteľné pre hráča, nestojí za mzdu trénera |
| **20 %** | **+2,0 OVR (≈ 2 %)** | **8 → 26 %** | **odporúčam: viditeľný, ale stále doplnok k zázemiu a talentu** |
| 25 % | +2,5 | 8 → 31 % | prijateľná horná hranica |
| 30 % | +2,9 | 8 → 36 % | už posúva elitu; zvážiť len s dodatočnou brzdou (nižší strop talentu) |
| 40–50 % | +3,8 až +4,6 | 8 → 45–55 % | neodporúčam: elita sa stáva štandardom, bonus je silnejší než celé tréningové centrum |

**Prečo 20 %:** (1) na priemernom jazdcovi je efekt rádovo ako jeden stupeň tréningového centra až akadémie a hráč ho pocíti, nie je to však skok; (2) tréner na 100 % dá +2 OVR, čo je porovnateľné s akadémiou úrovne 15 pri odchode juniora alebo s tréningovým centrom; vyšší bonus by tréner postavil nad všetky ostatné zázemia; (3) elita 180+ zostáva zriedkavá celkovo (0,47 % oproti F4 cieľu 0,26 %), pre výnimočné talenty v najlepšom zázemí sa ale zvýši na ~26 %, čo je ešte „kvalitná odmena“ a nie „samozrejmosť“.

**Dlhodobý vplyv na vyváženosť:**
- Bonus sa po 5 sezónach u všetkých aktívnych manažérov zarovná na plnú hodnotu; **rozdiel medzi manažérmi sa preto nevytvára „kvalitou trénera“ ale len tým, či vôbec majú tréner**. Ak chceš, aby výber a výmena trénera mala dlhodobý zmysel, je potrebné to riešiť mimo bonusu (napr. cena podľa skúseností, špecializácia, alebo pomalšie 1 pb/týždeň). Pri +2 pb/týždeň to nie je zmysluplné rozhodnutie po 5. sezóne.
- Tréner nemení stropy (Potenciál zostáva limit); bonus iba skracuje cestu k nim. Preto sa postupne „kompresne“ zhodujú manažéri s trénerom a bez neho.
- Nízky Potenciál sa trénerom nezachráni (slabý talent: +3,6 pri 30 %, ale stále ~89 OVR PROD).
- **Cena (nesimulovaná):** mzda sa podľa `STAFF_SALARY` násobí 2^(skúsenosti/25): tréner so 100 % stojí 16× základ, po dosiahnutí 100 % ďalej rastie o 15 % za 10 týždňov. Takže bonus za +2 OVR je v praxi drahý a ekonomika ho zrejme zvýši hraničné. Bez návrhu ekonomiky (ktorý ešte neexistuje) neviem posúdiť, či je 20 % príliš málo alebo veľa; otvorená otázka.

## 7. Čo je potrebné vedieť o spoľahlivosti
- Simulácia je **deterministická**: tréning v hre nemá náhodu, rozdiely sú len z populácie a bonusu. Preto nie sú uvedené intervaly spoľahlivosti; pri 10 000 jazdcoch je chyba priemeru ~0,1–0,2 OVR (σ ≈ 11–21), rozdiely medzi variantmi sú párované (tí istí jazdci), takže sú presnejšie.
- Čísla v EXP režime závisia od neschváleného predpokladu rastu Skúseností a Taktiky; **relatívne rozdiely medzi bonusmi sú v PROD aj EXP rovnaké** (kap. 3.1), absolútne prahy 140–180 ale nie. Hodnoty PROD sú to, čo hra dnes naozaj počíta.
- Simulácia nebola porovnaná s databázou jazdec po jazdcovi (to robí existujúci `trainingParity.cli.ts` pre jadro; ja som jadro len volal).
- Nič z toho nie je odporúčaním meniť existujúci tréning, zázemie ani OVR.

## 8. Reprodukcia
`cd apps/web && npx tsx --tsconfig tsconfig.json ../../tools/sim-trener/sim.ts <main|elite|u19|u23> <none|long|repl|ideal> <bonus %> <TC stupeň | úroveň akadémie> 10000 /tmp/simres` (167 behov, ~15 s každý), potom `python3 tools/sim-trener/analyze.py`. Seed základu: 20261216. Vstupy sú len kód hry; žiadna databáza.
