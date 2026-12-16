# Tabuľky simulácie bicyklov (generované skriptom analyze.py)

## A. Výkonnosť – skutočný pretekový engine

Pole 40 jazdcov, polovica (náhodná) na bicykli úrovne `cap`, druhá na úrovni 1; rovnaké polia a seedy vo všetkých variantoch. Δt = zmena času oproti behu, kde majú všetci úroveň 1 (záporné = rýchlejší). „Rozdiel proti ostatným“ = Δt ostatných − Δt vybavených (rozdiel v čase medzi oboma polovicami sa zvyšuje aj tým, že vybavení ťahajú skupiny).

### A1. Rovina – maximálny bonus úrovne 10 oproti úrovni 1 a ligové stropy (pole „narrow“ = OVR 69–75)

| Max. bonus L10 | Úroveň bicykla | Δt vybavených (s) | Δt (%) | Rozdiel proti ostatným (s) | Zisk poradia (miest) | Víťaz z vybavených (pred bicyklom) |
|---|---|---|---|---|---|---|
| 2 % | 2 | -16,3 | -0,12 | 32,9 | 0,1 | 52 % (50 %) |
| 2 % | 4 | -45,4 | -0,32 | 98,8 | 0,3 | 55 % (50 %) |
| 2 % | 6 | -78,1 | -0,55 | 164,3 | 0,6 | 58 % (50 %) |
| 2 % | 8 | -106,8 | -0,75 | 227,0 | 0,8 | 62 % (50 %) |
| 2 % | 10 | -137,8 | -0,97 | 289,8 | 1,1 | 67 % (50 %) |
| 3 % | 2 | -23,6 | -0,17 | 49,4 | 0,1 | 53 % (50 %) |
| 3 % | 4 | -71,0 | -0,50 | 147,3 | 0,5 | 57 % (50 %) |
| 3 % | 6 | -116,0 | -0,82 | 244,3 | 0,9 | 63 % (50 %) |
| 3 % | 8 | -157,8 | -1,11 | 336,2 | 1,2 | 69 % (50 %) |
| 3 % | 10 | -199,3 | -1,40 | 433,5 | 1,6 | 73 % (50 %) |
| 4,5 % | 2 | -33,4 | -0,23 | 72,8 | 0,2 | 54 % (50 %) |
| 4,5 % | 4 | -102,8 | -0,72 | 219,2 | 0,8 | 62 % (50 %) |
| 4,5 % | 6 | -167,6 | -1,18 | 361,2 | 1,3 | 70 % (50 %) |
| 4,5 % | 8 | -226,0 | -1,58 | 500,2 | 1,9 | 76 % (50 %) |
| 4,5 % | 10 | -279,1 | -1,94 | 634,0 | 2,3 | 82 % (50 %) |
| 6 % | 2 | -45,4 | -0,32 | 98,8 | 0,3 | 55 % (50 %) |
| 6 % | 4 | -137,8 | -0,97 | 289,8 | 1,1 | 67 % (50 %) |
| 6 % | 6 | -216,6 | -1,52 | 477,6 | 1,8 | 75 % (50 %) |
| 6 % | 8 | -288,1 | -2,01 | 655,7 | 2,4 | 83 % (50 %) |
| 6 % | 10 | -352,8 | -2,45 | 825,4 | 3,0 | 89 % (50 %) |

### A1. Kopce – maximálny bonus úrovne 10 oproti úrovni 1 a ligové stropy (pole „narrow“ = OVR 69–75)

| Max. bonus L10 | Úroveň bicykla | Δt vybavených (s) | Δt (%) | Rozdiel proti ostatným (s) | Zisk poradia (miest) | Víťaz z vybavených (pred bicyklom) |
|---|---|---|---|---|---|---|
| 2 % | 2 | -14,3 | -0,09 | 27,2 | 0,2 | 54 % (51 %) |
| 2 % | 4 | -35,1 | -0,22 | 72,7 | 0,5 | 57 % (51 %) |
| 2 % | 6 | -62,1 | -0,39 | 124,9 | 0,8 | 63 % (51 %) |
| 2 % | 8 | -84,4 | -0,53 | 173,0 | 1,2 | 69 % (51 %) |
| 2 % | 10 | -108,9 | -0,69 | 224,2 | 1,5 | 73 % (51 %) |
| 3 % | 2 | -17,0 | -0,11 | 36,4 | 0,2 | 55 % (51 %) |
| 3 % | 4 | -55,5 | -0,35 | 112,4 | 0,7 | 63 % (51 %) |
| 3 % | 6 | -90,7 | -0,57 | 187,6 | 1,3 | 70 % (51 %) |
| 3 % | 8 | -124,6 | -0,79 | 259,6 | 1,7 | 77 % (51 %) |
| 3 % | 10 | -157,6 | -1,00 | 334,4 | 2,2 | 82 % (51 %) |
| 4,5 % | 2 | -27,3 | -0,17 | 55,3 | 0,4 | 56 % (51 %) |
| 4,5 % | 4 | -81,0 | -0,51 | 167,5 | 1,1 | 68 % (51 %) |
| 4,5 % | 6 | -133,1 | -0,84 | 279,0 | 1,9 | 78 % (51 %) |
| 4,5 % | 8 | -182,3 | -1,16 | 389,4 | 2,6 | 88 % (51 %) |
| 4,5 % | 10 | -232,5 | -1,48 | 506,6 | 3,3 | 91 % (51 %) |
| 6 % | 2 | -35,1 | -0,22 | 72,7 | 0,5 | 57 % (51 %) |
| 6 % | 4 | -108,9 | -0,69 | 224,2 | 1,5 | 73 % (51 %) |
| 6 % | 6 | -174,6 | -1,11 | 371,3 | 2,5 | 86 % (51 %) |
| 6 % | 8 | -239,1 | -1,52 | 523,3 | 3,4 | 94 % (51 %) |
| 6 % | 10 | -298,8 | -1,90 | 673,7 | 4,3 | 97 % (51 %) |

### A1. Klasika – maximálny bonus úrovne 10 oproti úrovni 1 a ligové stropy (pole „narrow“ = OVR 69–75)

| Max. bonus L10 | Úroveň bicykla | Δt vybavených (s) | Δt (%) | Rozdiel proti ostatným (s) | Zisk poradia (miest) | Víťaz z vybavených (pred bicyklom) |
|---|---|---|---|---|---|---|
| 2 % | 2 | -11,6 | -0,08 | 24,1 | 0,2 | 51 % (46 %) |
| 2 % | 4 | -38,0 | -0,26 | 77,7 | 0,6 | 57 % (46 %) |
| 2 % | 6 | -62,0 | -0,42 | 129,2 | 1,0 | 62 % (46 %) |
| 2 % | 8 | -84,4 | -0,57 | 179,7 | 1,3 | 66 % (46 %) |
| 2 % | 10 | -110,4 | -0,75 | 236,1 | 1,8 | 72 % (46 %) |
| 3 % | 2 | -18,7 | -0,13 | 37,9 | 0,3 | 53 % (46 %) |
| 3 % | 4 | -56,8 | -0,39 | 116,5 | 0,9 | 60 % (46 %) |
| 3 % | 6 | -92,2 | -0,63 | 195,2 | 1,5 | 68 % (46 %) |
| 3 % | 8 | -128,2 | -0,87 | 275,4 | 2,1 | 75 % (46 %) |
| 3 % | 10 | -162,1 | -1,11 | 356,6 | 2,6 | 81 % (46 %) |
| 4,5 % | 2 | -28,8 | -0,20 | 58,1 | 0,4 | 56 % (46 %) |
| 4,5 % | 4 | -81,4 | -0,55 | 173,0 | 1,3 | 66 % (46 %) |
| 4,5 % | 6 | -136,5 | -0,93 | 295,0 | 2,2 | 76 % (46 %) |
| 4,5 % | 8 | -187,6 | -1,28 | 415,0 | 3,0 | 84 % (46 %) |
| 4,5 % | 10 | -235,6 | -1,61 | 533,3 | 3,8 | 89 % (46 %) |
| 6 % | 2 | -38,0 | -0,26 | 77,7 | 0,6 | 57 % (46 %) |
| 6 % | 4 | -110,4 | -0,75 | 236,1 | 1,8 | 72 % (46 %) |
| 6 % | 6 | -178,8 | -1,22 | 395,1 | 2,9 | 83 % (46 %) |
| 6 % | 8 | -242,6 | -1,66 | 551,1 | 4,0 | 90 % (46 %) |
| 6 % | 10 | -302,5 | -2,07 | 707,3 | 4,8 | 95 % (46 %) |

### A1. Hory – maximálny bonus úrovne 10 oproti úrovni 1 a ligové stropy (pole „narrow“ = OVR 69–75)

| Max. bonus L10 | Úroveň bicykla | Δt vybavených (s) | Δt (%) | Rozdiel proti ostatným (s) | Zisk poradia (miest) | Víťaz z vybavených (pred bicyklom) |
|---|---|---|---|---|---|---|
| 2 % | 2 | -18,2 | -0,09 | 33,1 | 0,2 | 54 % (50 %) |
| 2 % | 4 | -43,4 | -0,22 | 90,0 | 0,5 | 59 % (50 %) |
| 2 % | 6 | -68,1 | -0,35 | 147,0 | 0,9 | 62 % (50 %) |
| 2 % | 8 | -99,0 | -0,51 | 211,5 | 1,3 | 69 % (50 %) |
| 2 % | 10 | -122,7 | -0,64 | 266,7 | 1,7 | 70 % (50 %) |
| 3 % | 2 | -23,7 | -0,12 | 45,7 | 0,3 | 55 % (50 %) |
| 3 % | 4 | -62,0 | -0,32 | 133,2 | 0,8 | 60 % (50 %) |
| 3 % | 6 | -105,3 | -0,55 | 224,0 | 1,4 | 68 % (50 %) |
| 3 % | 8 | -142,2 | -0,74 | 309,9 | 1,9 | 73 % (50 %) |
| 3 % | 10 | -181,2 | -0,95 | 399,5 | 2,4 | 80 % (50 %) |
| 4,5 % | 2 | -29,6 | -0,15 | 64,2 | 0,4 | 57 % (50 %) |
| 4,5 % | 4 | -92,5 | -0,48 | 198,4 | 1,3 | 66 % (50 %) |
| 4,5 % | 6 | -152,9 | -0,80 | 336,0 | 2,1 | 73 % (50 %) |
| 4,5 % | 8 | -206,6 | -1,08 | 463,6 | 2,9 | 88 % (50 %) |
| 4,5 % | 10 | -273,7 | -1,43 | 605,4 | 3,6 | 91 % (50 %) |
| 6 % | 2 | -43,4 | -0,22 | 90,0 | 0,5 | 59 % (50 %) |
| 6 % | 4 | -122,7 | -0,64 | 266,7 | 1,7 | 70 % (50 %) |
| 6 % | 6 | -200,2 | -1,05 | 441,8 | 2,7 | 87 % (50 %) |
| 6 % | 8 | -279,3 | -1,47 | 627,3 | 3,7 | 94 % (50 %) |
| 6 % | 10 | -346,8 | -1,82 | 803,8 | 4,6 | 96 % (50 %) |

### A2. Ekvivalent bicykla v bodoch OVR (rozdiel proti ostatným ÷ rozdiel času na 1 bod OVR v poli)

| Profil | Max. bonus | Rozdiel času L10 vs L1 (s) | s na 1 OVR (úzke pole) | Ekvivalent (OVR) | s na 1 OVR (široké pole 65–95) |
|---|---|---|---|---|---|
| Rovina | 2 % | 289,8 | 240 | 1,2 | 204 |
| Rovina | 3 % | 433,5 | 240 | 1,8 | 204 |
| Rovina | 4,5 % | 634,0 | 240 | 2,6 | 204 |
| Rovina | 6 % | 825,4 | 240 | 3,4 | 204 |
| Kopce | 2 % | 224,2 | 166 | 1,3 | 148 |
| Kopce | 3 % | 334,4 | 166 | 2,0 | 148 |
| Kopce | 4,5 % | 506,6 | 166 | 3,0 | 148 |
| Kopce | 6 % | 673,7 | 166 | 4,0 | 148 |
| Klasika | 2 % | 236,1 | 136 | 1,7 | 117 |
| Klasika | 3 % | 356,6 | 136 | 2,6 | 117 |
| Klasika | 4,5 % | 533,3 | 136 | 3,9 | 117 |
| Klasika | 6 % | 707,3 | 136 | 5,2 | 117 |
| Hory | 2 % | 266,7 | 192 | 1,4 | 170 |
| Hory | 3 % | 399,5 | 192 | 2,1 | 170 |
| Hory | 4,5 % | 605,4 | 192 | 3,1 | 170 |
| Hory | 6 % | 803,8 | 192 | 4,2 | 170 |

### A3. Podiel komponentov na účinku (len jeden komponent na úrovni 10, max. bonus 4,5 %, váhy V1)

| Profil | Rám | Kolesá | Plášte | Brzdy | Pohon | Celý bicykel L10 (s) |
|---|---|---|---|---|---|---|
| Rovina | 131,8 s (20 %) | 200,2 s (30 %) | 166,0 s (25 %) | 0,0 s (0 %) | 166,0 s (25 %) | 634,0 |
| Kopce | 108,6 s (21 %) | 137,7 s (27 %) | 97,7 s (19 %) | 21,2 s (4 %) | 145,5 s (28 %) | 506,6 |
| Klasika | 95,1 s (18 %) | 123,7 s (24 %) | 150,7 s (29 %) | 41,4 s (8 %) | 108,4 s (21 %) | 533,3 |
| Hory | 140,3 s (23 %) | 168,4 s (27 %) | 108,7 s (18 %) | 31,7 s (5 %) | 166,4 s (27 %) | 605,4 |

### A4. Citlivosť na rozdelenie váh a krivku úrovní (rozdiel proti ostatným, s; max. bonus 4,5 %)

| Profil | Súčet komponentov V1 | V2 rovnomerne | V3 rám+kolesá | L4 lineárne | L4 klesajúci výnos | L10 klesajúci výnos |
|---|---|---|---|---|---|---|
| Rovina | 664,0 | 659,1 | 656,2 | 219,2 | 374,9 | 634,0 |
| Kopce | 510,6 | 498,9 | 506,2 | 167,5 | 291,1 | 506,6 |
| Klasika | 519,3 | 512,2 | 521,8 | 173,0 | 306,2 | 533,3 |
| Hory | 615,6 | 597,9 | 597,7 | 198,4 | 347,3 | 605,4 |

### A5. Širšie pole (OVR 65–95): pravdepodobnosť, že jazdec na L10 predbehne jazdca, ktorý je o `gap` bodov OVR lepší a je na L1

| Profil | Max. bonus | lepší o 0–2 OVR (pred → po) | o 2–4 | o 4+ |
|---|---|---|---|---|
| Rovina | 2 % | 43 → 50 % | 35 → 40 % | 26 → 30 % |
| Rovina | 4,5 % | 43 → 58 % | 35 → 48 % | 26 → 37 % |
| Rovina | 6 % | 43 → 62 % | 35 → 53 % | 26 → 41 % |
| Kopce | 2 % | 41 → 50 % | 29 → 38 % | 18 → 23 % |
| Kopce | 4,5 % | 41 → 63 % | 29 → 50 % | 18 → 33 % |
| Kopce | 6 % | 41 → 69 % | 29 → 57 % | 18 → 39 % |
| Klasika | 2 % | 42 → 53 % | 32 → 42 % | 21 → 29 % |
| Klasika | 4,5 % | 42 → 66 % | 32 → 55 % | 21 → 42 % |
| Klasika | 6 % | 42 → 72 % | 32 → 63 % | 21 → 48 % |
| Hory | 2 % | 40 → 51 % | 29 → 39 % | 17 → 23 % |
| Hory | 4,5 % | 40 → 63 % | 29 → 51 % | 17 → 33 % |
| Hory | 6 % | 40 → 70 % | 29 → 59 % | 17 → 40 % |


## B. Opotrebovanie, servis a DNF (experimentálny model; N = 3 000 manažérov × 6 sezón na konfiguráciu, spoločné náhodné vstupy)

Etapy podľa ligy: Rookie 3, Amateur 4, Continental 4, Pro 4, Elite 5 (`LEAGUE_RACE_DAYS`); Tour z `data/tours.ts` (5 Tour; dve majú len 3 etapy), 3 Tour za sezónu.

### B0. Kalibrácia: technické opotrebovanie (%) jednej Tour bez servisu, úroveň 1, bez náhodného šumu

Cieľ z dohôd (priemer cez 5 Tour, Rookie, prvé 3 etapy): rám 30, kolesá 60, plášte 90, brzdy 90, pohon 60.

| Liga | Tour | Etáp | km | Rám | Kolesá | Plášte | Brzdy | Pohon |
|---|---|---|---|---|---|---|---|---|
| Rookie | Danube Tour | 3 | 444 | 33 | 66 | 98 | 92 | 65 |
| Rookie | Coastal Tour | 3 | 342 | 25 | 51 | 74 | 57 | 47 |
| Rookie | Highlands Tour | 3 | 473 | 35 | 71 | 110 | 137 | 76 |
| Rookie | Northern Crown Tour | 3 | 386 | 29 | 57 | 86 | 84 | 57 |
| Rookie | Silver Horizon Tour | 3 | 366 | 27 | 54 | 82 | 81 | 55 |
| Amateur | Danube Tour | 4 | 615 | 46 | 92 | 140 | 160 | 95 |
| Amateur | Coastal Tour | 4 | 510 | 38 | 76 | 113 | 104 | 74 |
| Amateur | Highlands Tour | 4 | 641 | 48 | 97 | 151 | 203 | 106 |
| Amateur | Northern Crown Tour | 3 | 386 | 29 | 57 | 86 | 84 | 57 |
| Amateur | Silver Horizon Tour | 3 | 366 | 27 | 54 | 82 | 81 | 55 |
| Continental | Danube Tour | 4 | 615 | 46 | 92 | 140 | 160 | 95 |
| Continental | Coastal Tour | 4 | 510 | 38 | 76 | 113 | 104 | 74 |
| Continental | Highlands Tour | 4 | 641 | 48 | 97 | 151 | 203 | 106 |
| Continental | Northern Crown Tour | 3 | 386 | 29 | 57 | 86 | 84 | 57 |
| Continental | Silver Horizon Tour | 3 | 366 | 27 | 54 | 82 | 81 | 55 |
| Pro | Danube Tour | 4 | 615 | 46 | 92 | 140 | 160 | 95 |
| Pro | Coastal Tour | 4 | 510 | 38 | 76 | 113 | 104 | 74 |
| Pro | Highlands Tour | 4 | 641 | 48 | 97 | 151 | 203 | 106 |
| Pro | Northern Crown Tour | 3 | 386 | 29 | 57 | 86 | 84 | 57 |
| Pro | Silver Horizon Tour | 3 | 366 | 27 | 54 | 82 | 81 | 55 |
| Elite | Danube Tour | 5 | 771 | 58 | 116 | 179 | 221 | 123 |
| Elite | Coastal Tour | 5 | 658 | 49 | 98 | 145 | 128 | 94 |
| Elite | Highlands Tour | 5 | 679 | 51 | 102 | 160 | 218 | 113 |
| Elite | Northern Crown Tour | 3 | 386 | 29 | 57 | 86 | 84 | 57 |
| Elite | Silver Horizon Tour | 3 | 366 | 27 | 54 | 82 | 81 | 55 |

### B1. Politiky servisu (bicykel na úrovni ligového stropu, životnosť stredná, zníženie opotrebovania L10 = 0,65)

**Rookie** (úroveň 2, 3.0 etapy/Tour v priemere)

| Politika | Servisov komponentov / sezónu | Návštev servisu / sezónu | Výmen / sezónu | Porúch / sezónu | Strata času z porúch (s/sezónu) | DNF (% Tour) | Dokončené Tour (%) |
|---|---|---|---|---|---|---|---|
| Bez servisu | 0,0 | 0,0 | 0,00 | 0,10 | 6 | 95,7 | 4,3 |
| Servis iba pred Tour | 13,3 | 2,8 | 0,83 | 0,72 | 43 | 23,9 | 76,1 |
| Servis medzi každými etapami | 43,3 | 8,8 | 0,83 | 0,49 | 30 | 0,1 | 99,9 |
| Auto servis pri 30 % opotrebovania | 20,6 | 7,4 | 0,83 | 0,56 | 34 | 0,1 | 99,9 |
| Auto servis pri 40 % opotrebovania | 16,4 | 6,7 | 0,83 | 0,61 | 37 | 1,0 | 99,0 |
| Auto servis pri 50 % opotrebovania | 13,7 | 6,5 | 0,83 | 0,67 | 40 | 1,3 | 98,7 |
| Auto servis pri 60 % opotrebovania | 12,1 | 6,1 | 0,83 | 0,73 | 44 | 6,4 | 93,6 |
| Auto servis pri 70 % opotrebovania | 10,0 | 5,4 | 0,83 | 0,78 | 47 | 23,9 | 76,1 |
| Auto servis pri 80 % opotrebovania | 7,0 | 4,2 | 0,55 | 0,71 | 43 | 55,6 | 44,4 |
| Auto servis pri 90 % opotrebovania | 4,8 | 3,4 | 0,33 | 0,58 | 35 | 80,4 | 19,6 |

**Amateur** (úroveň 4, 3.6 etapy/Tour v priemere)

| Politika | Servisov komponentov / sezónu | Návštev servisu / sezónu | Výmen / sezónu | Porúch / sezónu | Strata času z porúch (s/sezónu) | DNF (% Tour) | Dokončené Tour (%) |
|---|---|---|---|---|---|---|---|
| Bez servisu | 0,0 | 0,0 | 0,00 | 0,10 | 6 | 97,2 | 2,8 |
| Servis iba pred Tour | 13,4 | 2,8 | 0,74 | 0,80 | 48 | 50,1 | 49,9 |
| Servis medzi každými etapami | 52,4 | 10,6 | 0,85 | 0,59 | 35 | 0,0 | 100,0 |
| Auto servis pri 30 % opotrebovania | 24,0 | 8,7 | 0,85 | 0,68 | 41 | 0,1 | 99,9 |
| Auto servis pri 40 % opotrebovania | 20,0 | 8,1 | 0,85 | 0,73 | 44 | 0,4 | 99,6 |
| Auto servis pri 50 % opotrebovania | 16,8 | 7,9 | 0,85 | 0,80 | 48 | 2,2 | 97,8 |
| Auto servis pri 60 % opotrebovania | 14,4 | 7,2 | 0,83 | 0,85 | 51 | 16,7 | 83,3 |
| Auto servis pri 70 % opotrebovania | 11,0 | 6,2 | 0,79 | 0,91 | 55 | 36,2 | 63,8 |
| Auto servis pri 80 % opotrebovania | 8,5 | 4,8 | 0,44 | 0,86 | 52 | 59,4 | 40,6 |
| Auto servis pri 90 % opotrebovania | 5,2 | 3,5 | 0,33 | 0,66 | 40 | 85,1 | 14,9 |

**Continental** (úroveň 6, 3.6 etapy/Tour v priemere)

| Politika | Servisov komponentov / sezónu | Návštev servisu / sezónu | Výmen / sezónu | Porúch / sezónu | Strata času z porúch (s/sezónu) | DNF (% Tour) | Dokončené Tour (%) |
|---|---|---|---|---|---|---|---|
| Bez servisu | 0,0 | 0,0 | 0,00 | 0,11 | 6 | 96,6 | 3,4 |
| Servis iba pred Tour | 13,8 | 2,8 | 0,33 | 0,79 | 47 | 41,2 | 58,8 |
| Servis medzi každými etapami | 52,7 | 10,6 | 0,48 | 0,58 | 35 | 0,0 | 100,0 |
| Auto servis pri 30 % opotrebovania | 22,6 | 8,5 | 0,48 | 0,67 | 40 | 0,0 | 100,0 |
| Auto servis pri 40 % opotrebovania | 18,8 | 8,2 | 0,48 | 0,72 | 43 | 0,2 | 99,8 |
| Auto servis pri 50 % opotrebovania | 16,1 | 7,7 | 0,47 | 0,79 | 47 | 3,2 | 96,8 |
| Auto servis pri 60 % opotrebovania | 13,0 | 6,9 | 0,39 | 0,85 | 51 | 17,6 | 82,4 |
| Auto servis pri 70 % opotrebovania | 10,7 | 6,2 | 0,37 | 0,94 | 56 | 29,7 | 70,3 |
| Auto servis pri 80 % opotrebovania | 8,6 | 5,1 | 0,33 | 0,92 | 55 | 52,2 | 47,8 |
| Auto servis pri 90 % opotrebovania | 5,3 | 3,6 | 0,26 | 0,70 | 42 | 81,3 | 18,7 |

**Pro** (úroveň 8, 3.6 etapy/Tour v priemere)

| Politika | Servisov komponentov / sezónu | Návštev servisu / sezónu | Výmen / sezónu | Porúch / sezónu | Strata času z porúch (s/sezónu) | DNF (% Tour) | Dokončené Tour (%) |
|---|---|---|---|---|---|---|---|
| Bez servisu | 0,0 | 0,0 | 0,00 | 0,11 | 7 | 96,6 | 3,4 |
| Servis iba pred Tour | 13,8 | 2,8 | 0,33 | 0,77 | 46 | 40,1 | 59,9 |
| Servis medzi každými etapami | 52,9 | 10,6 | 0,33 | 0,58 | 34 | 0,0 | 100,0 |
| Auto servis pri 30 % opotrebovania | 21,5 | 8,2 | 0,33 | 0,66 | 40 | 0,0 | 100,0 |
| Auto servis pri 40 % opotrebovania | 17,5 | 8,2 | 0,33 | 0,72 | 43 | 0,0 | 100,0 |
| Auto servis pri 50 % opotrebovania | 14,9 | 7,4 | 0,33 | 0,77 | 46 | 4,1 | 95,9 |
| Auto servis pri 60 % opotrebovania | 12,0 | 6,9 | 0,33 | 0,88 | 53 | 9,9 | 90,1 |
| Auto servis pri 70 % opotrebovania | 10,4 | 6,1 | 0,33 | 0,95 | 57 | 20,7 | 79,3 |
| Auto servis pri 80 % opotrebovania | 8,0 | 5,0 | 0,33 | 0,93 | 56 | 48,2 | 51,8 |
| Auto servis pri 90 % opotrebovania | 5,3 | 3,6 | 0,13 | 0,75 | 45 | 76,5 | 23,5 |

**Elite** (úroveň 10, 4.2 etapy/Tour v priemere)

| Politika | Servisov komponentov / sezónu | Návštev servisu / sezónu | Výmen / sezónu | Porúch / sezónu | Strata času z porúch (s/sezónu) | DNF (% Tour) | Dokončené Tour (%) |
|---|---|---|---|---|---|---|---|
| Bez servisu | 0,0 | 0,0 | 0,00 | 0,11 | 7 | 96,7 | 3,3 |
| Servis iba pred Tour | 13,8 | 2,8 | 0,33 | 0,83 | 50 | 42,8 | 57,2 |
| Servis medzi každými etapami | 61,9 | 12,4 | 0,34 | 0,66 | 40 | 0,0 | 100,0 |
| Auto servis pri 30 % opotrebovania | 23,3 | 9,6 | 0,34 | 0,76 | 45 | 0,0 | 100,0 |
| Auto servis pri 40 % opotrebovania | 19,0 | 9,2 | 0,34 | 0,82 | 49 | 0,0 | 100,0 |
| Auto servis pri 50 % opotrebovania | 15,4 | 8,7 | 0,33 | 0,91 | 55 | 0,5 | 99,5 |
| Auto servis pri 60 % opotrebovania | 12,9 | 7,7 | 0,33 | 1,00 | 60 | 4,2 | 95,8 |
| Auto servis pri 70 % opotrebovania | 10,9 | 6,9 | 0,33 | 1,09 | 65 | 14,4 | 85,6 |
| Auto servis pri 80 % opotrebovania | 8,7 | 5,7 | 0,33 | 1,09 | 66 | 36,7 | 63,3 |
| Auto servis pri 90 % opotrebovania | 5,6 | 3,8 | 0,14 | 0,87 | 52 | 71,3 | 28,7 |

### B2. Zníženie opotrebovania pri vyšších úrovniach (násobok pri L10; L1 = 1) – servis iba pred Tour / auto 60 %

| Liga | Násobok pri L10 | DNF pri servise pred Tour (%) | Servisov komponentov / sezónu (auto 60 %) | DNF auto 60 % (%) | Porúch / sezónu (auto 60 %) |
|---|---|---|---|---|---|
| Rookie | 1,00 | 28,7 | 12,4 | 6,6 | 0,74 |
| Rookie | 0,80 | 25,7 | 12,3 | 6,3 | 0,74 |
| Rookie | 0,65 | 23,9 | 12,1 | 6,4 | 0,73 |
| Rookie | 0,50 | 22,5 | 12,0 | 6,5 | 0,73 |
| Amateur | 1,00 | 60,2 | 16,1 | 14,0 | 0,89 |
| Amateur | 0,80 | 56,8 | 15,3 | 15,1 | 0,86 |
| Amateur | 0,65 | 50,1 | 14,4 | 16,7 | 0,85 |
| Amateur | 0,50 | 43,2 | 13,3 | 18,0 | 0,84 |
| Continental | 1,00 | 60,2 | 16,3 | 14,1 | 0,89 |
| Continental | 0,80 | 51,1 | 14,8 | 16,4 | 0,85 |
| Continental | 0,65 | 41,2 | 13,0 | 17,6 | 0,85 |
| Continental | 0,50 | 40,1 | 11,9 | 9,1 | 0,88 |
| Pro | 1,00 | 60,2 | 16,4 | 14,2 | 0,89 |
| Pro | 0,80 | 44,4 | 13,8 | 17,7 | 0,85 |
| Pro | 0,65 | 40,1 | 12,0 | 9,9 | 0,88 |
| Pro | 0,50 | 27,3 | 10,7 | 2,0 | 0,87 |
| Elite | 1,00 | 60,5 | 18,5 | 14,1 | 1,00 |
| Elite | 0,80 | 60,2 | 14,9 | 21,0 | 0,97 |
| Elite | 0,65 | 42,8 | 12,9 | 4,2 | 1,00 |
| Elite | 0,50 | 39,1 | 10,3 | 0,1 | 0,99 |

### B3. Životnosť – počet etáp, Tour a sezón pred nutnou výmenou (všetky komponenty na rovnakej úrovni, auto servis 60 %, 24 sezón)

**Rookie, životnosť „krátka“**

| Úroveň | Rám | Kolesá | Plášte | Brzdy | Pohon |
|---|---|---|---|---|---|
| 1 | 43 et. / 14.2 Tour / 4.7 sez. | 25 et. / 8.3 Tour / 2.8 sez. | 7 et. / 2.3 Tour / 0.8 sez. | 7 et. / 2.3 Tour / 0.8 sez. | 16 et. / 5.3 Tour / 1.8 sez. |
| 2 | 48 et. / 15.9 Tour / 5.3 sez. | 28 et. / 9.3 Tour / 3.1 sez. | 8 et. / 2.8 Tour / 0.9 sez. | 8 et. / 2.6 Tour / 0.9 sez. | 18 et. / 6.0 Tour / 2.0 sez. |
| 4 | 58 et. / 19.3 Tour / 6.4 sez. | 34 et. / 11.3 Tour / 3.8 sez. | 10 et. / 3.3 Tour / 1.1 sez. | 10 et. / 3.4 Tour / 1.1 sez. | 22 et. / 7.3 Tour / 2.4 sez. |
| 6 | 68 et. / 22.6 Tour / 7.5 sez. | 40 et. / 13.3 Tour / 4.4 sez. | 12 et. / 4.0 Tour / 1.3 sez. | 12 et. / 4.0 Tour / 1.3 sez. | 26 et. / 8.7 Tour / 2.9 sez. |
| 8 | 78 et. / 25.9 Tour / 8.6 sez. | 46 et. / 15.3 Tour / 5.1 sez. | 14 et. / 4.7 Tour / 1.6 sez. | 14 et. / 4.7 Tour / 1.6 sez. | 30 et. / 10.0 Tour / 3.3 sez. |
| 10 | 88 et. / 29.3 Tour / 9.8 sez. | 52 et. / 17.3 Tour / 5.8 sez. | 16 et. / 5.3 Tour / 1.8 sez. | 16 et. / 5.3 Tour / 1.8 sez. | 34 et. / 11.3 Tour / 3.8 sez. |

**Rookie, životnosť „stredná“**

| Úroveň | Rám | Kolesá | Plášte | Brzdy | Pohon |
|---|---|---|---|---|---|
| 1 | 87 et. / 29.1 Tour / 9.7 sez. | 52 et. / 17.2 Tour / 5.7 sez. | 16 et. / 5.3 Tour / 1.8 sez. | 16 et. / 5.3 Tour / 1.8 sez. | 34 et. / 11.3 Tour / 3.8 sez. |
| 2 | 107 et. / 35.6 Tour / 11.9 sez. | 64 et. / 21.2 Tour / 7.1 sez. | 20 et. / 6.7 Tour / 2.2 sez. | 20 et. / 6.7 Tour / 2.2 sez. | 42 et. / 13.9 Tour / 4.6 sez. |
| 4 | 148 et. / 49.2 Tour / 16.4 sez. | 88 et. / 29.3 Tour / 9.8 sez. | 28 et. / 9.4 Tour / 3.1 sez. | 28 et. / 9.4 Tour / 3.1 sez. | 58 et. / 19.3 Tour / 6.4 sez. |
| 6 | 187 et. / 62.5 Tour / 20.8 sez. | 112 et. / 37.2 Tour / 12.4 sez. | 36 et. / 12.0 Tour / 4.0 sez. | 36 et. / 12.0 Tour / 4.0 sez. | 74 et. / 24.6 Tour / 8.2 sez. |
| 8 | > 24 sez. | 135 et. / 45.2 Tour / 15.1 sez. | 44 et. / 14.7 Tour / 4.9 sez. | 44 et. / 14.6 Tour / 4.9 sez. | 90 et. / 29.9 Tour / 10.0 sez. |
| 10 | > 24 sez. | 159 et. / 53.1 Tour / 17.7 sez. | 52 et. / 17.3 Tour / 5.8 sez. | 52 et. / 17.3 Tour / 5.8 sez. | 105 et. / 35.1 Tour / 11.7 sez. |

**Rookie, životnosť „dlhá“**

| Úroveň | Rám | Kolesá | Plášte | Brzdy | Pohon |
|---|---|---|---|---|---|
| 1 | 176 et. / 58.7 Tour / 19.6 sez. | 105 et. / 34.9 Tour / 11.6 sez. | 34 et. / 11.3 Tour / 3.8 sez. | 34 et. / 11.3 Tour / 3.8 sez. | 69 et. / 23.1 Tour / 7.7 sez. |
| 2 | > 24 sez. | 141 et. / 47.0 Tour / 15.7 sez. | 46 et. / 15.3 Tour / 5.1 sez. | 46 et. / 15.3 Tour / 5.1 sez. | 93 et. / 31.1 Tour / 10.4 sez. |
| 4 | > 24 sez. | 212 et. / 70.5 Tour / 23.5 sez. | 70 et. / 23.3 Tour / 7.8 sez. | 70 et. / 23.3 Tour / 7.8 sez. | 141 et. / 47.2 Tour / 15.7 sez. |
| 6 | > 24 sez. | > 24 sez. | 94 et. / 31.3 Tour / 10.4 sez. | 94 et. / 31.4 Tour / 10.5 sez. | 189 et. / 63.1 Tour / 21.0 sez. |
| 8 | > 24 sez. | > 24 sez. | 118 et. / 39.2 Tour / 13.1 sez. | 118 et. / 39.2 Tour / 13.1 sez. | > 24 sez. |
| 10 | > 24 sez. | > 24 sez. | 141 et. / 47.1 Tour / 15.7 sez. | 142 et. / 47.2 Tour / 15.7 sez. | > 24 sez. |

**Elite, životnosť „krátka“**

| Úroveň | Rám | Kolesá | Plášte | Brzdy | Pohon |
|---|---|---|---|---|---|
| 1 | 41 et. / 9.8 Tour / 3.3 sez. | 24 et. / 5.6 Tour / 1.9 sez. | 6 et. / 1.4 Tour / 0.5 sez. | 5 et. / 1.3 Tour / 0.4 sez. | 14 et. / 3.4 Tour / 1.1 sez. |
| 2 | 46 et. / 10.9 Tour / 3.6 sez. | 26 et. / 6.3 Tour / 2.1 sez. | 7 et. / 1.6 Tour / 0.5 sez. | 6 et. / 1.3 Tour / 0.4 sez. | 16 et. / 3.8 Tour / 1.3 sez. |
| 4 | 55 et. / 13.1 Tour / 4.4 sez. | 32 et. / 7.6 Tour / 2.5 sez. | 9 et. / 2.1 Tour / 0.7 sez. | 7 et. / 1.8 Tour / 0.6 sez. | 20 et. / 4.7 Tour / 1.6 sez. |
| 6 | 64 et. / 15.3 Tour / 5.1 sez. | 37 et. / 8.9 Tour / 3.0 sez. | 10 et. / 2.5 Tour / 0.8 sez. | 9 et. / 2.1 Tour / 0.7 sez. | 23 et. / 5.5 Tour / 1.8 sez. |
| 8 | 75 et. / 17.8 Tour / 5.9 sez. | 44 et. / 10.4 Tour / 3.5 sez. | 12 et. / 3.0 Tour / 1.0 sez. | 11 et. / 2.7 Tour / 0.9 sez. | 27 et. / 6.5 Tour / 2.2 sez. |
| 10 | 85 et. / 20.3 Tour / 6.8 sez. | 50 et. / 11.9 Tour / 4.0 sez. | 15 et. / 3.5 Tour / 1.2 sez. | 13 et. / 3.0 Tour / 1.0 sez. | 31 et. / 7.4 Tour / 2.5 sez. |

**Elite, životnosť „stredná“**

| Úroveň | Rám | Kolesá | Plášte | Brzdy | Pohon |
|---|---|---|---|---|---|
| 1 | 85 et. / 20.2 Tour / 6.7 sez. | 50 et. / 11.9 Tour / 4.0 sez. | 15 et. / 3.5 Tour / 1.2 sez. | 12 et. / 2.9 Tour / 1.0 sez. | 31 et. / 7.4 Tour / 2.5 sez. |
| 2 | 104 et. / 24.8 Tour / 8.3 sez. | 61 et. / 14.6 Tour / 4.9 sez. | 18 et. / 4.3 Tour / 1.4 sez. | 16 et. / 3.8 Tour / 1.3 sez. | 39 et. / 9.2 Tour / 3.1 sez. |
| 4 | 142 et. / 33.7 Tour / 11.2 sez. | 84 et. / 20.0 Tour / 6.7 sez. | 26 et. / 6.1 Tour / 2.0 sez. | 23 et. / 5.5 Tour / 1.8 sez. | 53 et. / 12.7 Tour / 4.2 sez. |
| 6 | 180 et. / 42.8 Tour / 14.3 sez. | 107 et. / 25.4 Tour / 8.5 sez. | 33 et. / 7.9 Tour / 2.6 sez. | 30 et. / 7.1 Tour / 2.4 sez. | 68 et. / 16.2 Tour / 5.4 sez. |
| 8 | 220 et. / 52.4 Tour / 17.5 sez. | 131 et. / 31.1 Tour / 10.4 sez. | 41 et. / 9.8 Tour / 3.3 sez. | 37 et. / 8.7 Tour / 2.9 sez. | 84 et. / 19.9 Tour / 6.6 sez. |
| 10 | 261 et. / 62.1 Tour / 20.7 sez. | 155 et. / 36.9 Tour / 12.3 sez. | 49 et. / 11.7 Tour / 3.9 sez. | 44 et. / 10.4 Tour / 3.5 sez. | 99 et. / 23.6 Tour / 7.9 sez. |

**Elite, životnosť „dlhá“**

| Úroveň | Rám | Kolesá | Plášte | Brzdy | Pohon |
|---|---|---|---|---|---|
| 1 | 173 et. / 41.1 Tour / 13.7 sez. | 102 et. / 24.4 Tour / 8.1 sez. | 32 et. / 7.6 Tour / 2.5 sez. | 28 et. / 6.7 Tour / 2.2 sez. | 65 et. / 15.5 Tour / 5.2 sez. |
| 2 | 230 et. / 54.8 Tour / 18.3 sez. | 137 et. / 32.6 Tour / 10.9 sez. | 43 et. / 10.3 Tour / 3.4 sez. | 38 et. / 9.1 Tour / 3.0 sez. | 87 et. / 20.8 Tour / 6.9 sez. |
| 4 | > 24 sez. | 205 et. / 48.9 Tour / 16.3 sez. | 66 et. / 15.7 Tour / 5.2 sez. | 59 et. / 14.1 Tour / 4.7 sez. | 132 et. / 31.4 Tour / 10.5 sez. |
| 6 | > 24 sez. | 274 et. / 65.1 Tour / 21.7 sez. | 89 et. / 21.1 Tour / 7.0 sez. | 80 et. / 19.2 Tour / 6.4 sez. | 176 et. / 42.0 Tour / 14.0 sez. |
| 8 | > 24 sez. | > 24 sez. | 112 et. / 26.6 Tour / 8.9 sez. | 100 et. / 23.9 Tour / 8.0 sez. | 223 et. / 53.0 Tour / 17.7 sez. |
| 10 | > 24 sez. | > 24 sez. | 136 et. / 32.3 Tour / 10.8 sez. | 121 et. / 28.8 Tour / 9.6 sez. | 269 et. / 64.1 Tour / 21.4 sez. |

### B3c. Kombinácie rôznych úrovní (Elite, stredná životnosť) – priemerná životnosť v etapách

| Úrovne [rám, kolesá, plášte, brzdy, pohon] | Rám | Kolesá | Plášte | Brzdy | Pohon | Výmen / sezónu | DNF (%) |
|---|---|---|---|---|---|---|---|
| [1, 10, 10, 10, 10] | 85 | 155 | 49 | 44 | 99 | 0,76 | 4,0 |
| [10, 1, 1, 1, 1] | 261 | 50 | 15 | 12 | 31 | 2,38 | 14,0 |
| [10, 10, 1, 1, 1] | 261 | 155 | 15 | 12 | 31 | 2,21 | 14,0 |
| [1, 1, 10, 10, 1] | 85 | 50 | 49 | 44 | 31 | 1,22 | 4,0 |
| [5, 5, 5, 5, 5] | 161 | 95 | 30 | 26 | 61 | 1,11 | 19,8 |
| [1, 1, 1, 1, 10] | 85 | 50 | 15 | 12 | 99 | 2,18 | 14,0 |
| [10, 10, 10, 10, 1] | 261 | 155 | 49 | 44 | 31 | 0,95 | 4,0 |

### B4. Počet výmen za sezónu podľa životnosti (ligový strop, auto 60 %) – podklad pre ekonomiku

| Liga | Životnosť | Úroveň | Výmen Rám | Výmen Kolesá | Výmen Plášte | Výmen Brzdy | Výmen Pohon | Výmen spolu / sezónu | Servisov / sezónu | DNF (%) |
|---|---|---|---|---|---|---|---|---|---|---|
| Rookie | krátka | strop | 0,17 | 0,17 | 0,94 | 1,01 | 0,35 | 2,63 | 11,2 | 5,7 |
| Rookie | krátka | L1 | 0,17 | 0,31 | 1,18 | 1,15 | 0,49 | 3,30 | 11,2 | 5,0 |
| Rookie | stredná | strop | 0,00 | 0,00 | 0,33 | 0,33 | 0,17 | 0,83 | 12,1 | 6,4 |
| Rookie | stredná | L1 | 0,00 | 0,09 | 0,49 | 0,48 | 0,17 | 1,23 | 12,2 | 6,5 |
| Rookie | dlhá | strop | 0,00 | 0,00 | 0,17 | 0,17 | 0,00 | 0,33 | 12,4 | 6,7 |
| Rookie | dlhá | L1 | 0,00 | 0,00 | 0,17 | 0,17 | 0,00 | 0,33 | 12,7 | 7,1 |
| Amateur | krátka | strop | 0,17 | 0,19 | 1,03 | 1,20 | 0,42 | 3,00 | 13,0 | 16,8 |
| Amateur | krátka | L1 | 0,17 | 0,33 | 1,59 | 1,86 | 0,65 | 4,60 | 14,1 | 14,0 |
| Amateur | stredná | strop | 0,00 | 0,00 | 0,33 | 0,34 | 0,17 | 0,83 | 14,4 | 16,7 |
| Amateur | stredná | L1 | 0,00 | 0,17 | 0,64 | 0,72 | 0,25 | 1,78 | 15,7 | 13,6 |
| Amateur | dlhá | strop | 0,00 | 0,00 | 0,01 | 0,09 | 0,00 | 0,09 | 14,8 | 16,6 |
| Amateur | dlhá | L1 | 0,00 | 0,00 | 0,22 | 0,31 | 0,04 | 0,57 | 16,3 | 14,0 |
| Continental | krátka | strop | 0,00 | 0,17 | 0,83 | 0,91 | 0,33 | 2,25 | 11,7 | 17,6 |
| Continental | krátka | L1 | 0,17 | 0,33 | 1,59 | 1,86 | 0,65 | 4,60 | 14,1 | 14,0 |
| Continental | stredná | strop | 0,00 | 0,00 | 0,17 | 0,22 | 0,00 | 0,39 | 13,0 | 17,6 |
| Continental | stredná | L1 | 0,00 | 0,17 | 0,64 | 0,72 | 0,25 | 1,78 | 15,7 | 13,6 |
| Continental | dlhá | strop | 0,00 | 0,00 | 0,00 | 0,00 | 0,00 | 0,00 | 13,3 | 17,7 |
| Continental | dlhá | L1 | 0,00 | 0,00 | 0,22 | 0,31 | 0,04 | 0,57 | 16,3 | 14,0 |
| Pro | krátka | strop | 0,00 | 0,17 | 0,72 | 0,81 | 0,33 | 2,03 | 10,9 | 10,2 |
| Pro | krátka | L1 | 0,17 | 0,33 | 1,59 | 1,86 | 0,65 | 4,60 | 14,1 | 14,0 |
| Pro | stredná | strop | 0,00 | 0,00 | 0,17 | 0,17 | 0,00 | 0,33 | 12,0 | 9,9 |
| Pro | stredná | L1 | 0,00 | 0,17 | 0,64 | 0,72 | 0,25 | 1,78 | 15,7 | 13,6 |
| Pro | dlhá | strop | 0,00 | 0,00 | 0,00 | 0,00 | 0,00 | 0,00 | 12,2 | 9,9 |
| Pro | dlhá | L1 | 0,00 | 0,00 | 0,22 | 0,31 | 0,04 | 0,57 | 16,3 | 14,0 |
| Elite | krátka | strop | 0,00 | 0,17 | 0,75 | 0,88 | 0,33 | 2,12 | 11,9 | 5,4 |
| Elite | krátka | L1 | 0,17 | 0,41 | 1,88 | 2,14 | 0,75 | 5,35 | 16,4 | 14,5 |
| Elite | stredná | strop | 0,00 | 0,00 | 0,17 | 0,17 | 0,00 | 0,33 | 12,9 | 4,2 |
| Elite | stredná | L1 | 0,00 | 0,17 | 0,73 | 0,87 | 0,33 | 2,09 | 17,8 | 14,1 |
| Elite | dlhá | strop | 0,00 | 0,00 | 0,00 | 0,00 | 0,00 | 0,00 | 13,1 | 3,9 |
| Elite | dlhá | L1 | 0,00 | 0,00 | 0,32 | 0,33 | 0,15 | 0,81 | 18,3 | 14,1 |

### B5. Rám – servis približne raz za sezónu (auto servis, hranica opotrebovania rámu)

| Liga | Režim opotrebovania rámu | Servisov rámu / sezónu (hranica 60 %) | (70 %) | (80 %) |
|---|---|---|---|---|
| Rookie | podľa km (kalibrácia Rookie) | 1,22 | 1,00 | 0,70 |
| Rookie | normalizované na sezónu (30 %/Tour × 3) | 1,22 | 1,00 | 0,70 |
| Amateur | podľa km (kalibrácia Rookie) | 1,39 | 1,11 | 0,82 |
| Amateur | normalizované na sezónu (30 %/Tour × 3) | 1,13 | 0,87 | 0,65 |
| Continental | podľa km (kalibrácia Rookie) | 1,26 | 1,04 | 0,82 |
| Continental | normalizované na sezónu (30 %/Tour × 3) | 1,00 | 0,83 | 0,65 |
| Pro | podľa km (kalibrácia Rookie) | 1,17 | 0,99 | 0,76 |
| Pro | normalizované na sezónu (30 %/Tour × 3) | 0,94 | 0,80 | 0,60 |
| Elite | podľa km (kalibrácia Rookie) | 1,21 | 1,01 | 0,81 |
| Elite | normalizované na sezónu (30 %/Tour × 3) | 0,84 | 0,68 | 0,53 |

### B6. Mechanik (Amateur a vyššie; auto servis 60 %, stredná životnosť; bonusy pri 100 % skúsenostiach)

| Liga | Bonusy T/P/F (%) | Skúsenosti | Priem. skúsenosti | Servisov/sez. | Δ | Výmen/sez. | Δ | Porúch/sez. | Δ | DNF (%) |
|---|---|---|---|---|---|---|---|---|---|---|
| Amateur | bez mechanika | reálny rast | 70 % | 14,4 | — | 0,83 | — | 0,85 | — | 16,7 |
| Amateur | M1: 10 / 10 / 20 | reálny rast | 70 % | 13,1 | -9 % | 0,79 | -6 % | 0,73 | -14 % | 17,4 |
| Amateur | M1: 10 / 10 / 20 | 100 % | 100 % | 12,6 | -12 % | 0,71 | -15 % | 0,69 | -19 % | 17,2 |
| Amateur | M2: 20 / 20 / 35 | reálny rast | 70 % | 12,2 | -15 % | 0,61 | -27 % | 0,66 | -22 % | 12,6 |
| Amateur | M2: 20 / 20 / 35 | 100 % | 100 % | 11,7 | -19 % | 0,48 | -43 % | 0,58 | -32 % | 6,9 |
| Amateur | M3: 30 / 30 / 50 | reálny rast | 70 % | 11,7 | -19 % | 0,44 | -47 % | 0,56 | -34 % | 7,9 |
| Amateur | M3: 30 / 30 / 50 | 100 % | 100 % | 10,8 | -25 % | 0,35 | -58 % | 0,43 | -49 % | 2,2 |
| Amateur | len technické 30 | reálny rast | 70 % | 11,4 | -20 % | 0,84 | +1 % | 0,87 | +2 % | 8,0 |
| Amateur | len technické 30 | 100 % | 100 % | 10,5 | -27 % | 0,85 | +1 % | 0,87 | +2 % | 2,4 |
| Amateur | len trvalé 30 | reálny rast | 70 % | 14,6 | +2 % | 0,41 | -51 % | 0,85 | +0 % | 16,7 |
| Amateur | len trvalé 30 | 100 % | 100 % | 14,7 | +2 % | 0,34 | -60 % | 0,85 | +0 % | 16,6 |
| Amateur | len poruchy 50 | reálny rast | 70 % | 14,4 | +0 % | 0,83 | +0 % | 0,55 | -35 % | 16,7 |
| Amateur | len poruchy 50 | 100 % | 100 % | 14,4 | +0 % | 0,83 | +0 % | 0,42 | -50 % | 16,7 |
| Continental | bez mechanika | reálny rast | 70 % | 13,0 | — | 0,39 | — | 0,85 | — | 17,6 |
| Continental | M1: 10 / 10 / 20 | reálny rast | 70 % | 12,2 | -6 % | 0,36 | -9 % | 0,75 | -12 % | 12,5 |
| Continental | M1: 10 / 10 / 20 | 100 % | 100 % | 12,0 | -8 % | 0,35 | -11 % | 0,71 | -17 % | 9,4 |
| Continental | M2: 20 / 20 / 35 | reálny rast | 70 % | 11,7 | -10 % | 0,34 | -13 % | 0,66 | -22 % | 6,6 |
| Continental | M2: 20 / 20 / 35 | 100 % | 100 % | 11,1 | -15 % | 0,33 | -14 % | 0,57 | -33 % | 2,7 |
| Continental | M3: 30 / 30 / 50 | reálny rast | 70 % | 10,9 | -16 % | 0,33 | -14 % | 0,57 | -34 % | 3,7 |
| Continental | M3: 30 / 30 / 50 | 100 % | 100 % | 9,9 | -24 % | 0,33 | -14 % | 0,43 | -50 % | 0,6 |
| Continental | len technické 30 | reálny rast | 70 % | 10,8 | -17 % | 0,46 | +19 % | 0,87 | +2 % | 3,9 |
| Continental | len technické 30 | 100 % | 100 % | 9,8 | -24 % | 0,48 | +23 % | 0,86 | +1 % | 0,6 |
| Continental | len trvalé 30 | reálny rast | 70 % | 13,1 | +0 % | 0,33 | -14 % | 0,86 | +0 % | 17,6 |
| Continental | len trvalé 30 | 100 % | 100 % | 13,1 | +0 % | 0,33 | -14 % | 0,86 | +0 % | 17,6 |
| Continental | len poruchy 50 | reálny rast | 70 % | 13,0 | +0 % | 0,39 | +0 % | 0,55 | -35 % | 17,6 |
| Continental | len poruchy 50 | 100 % | 100 % | 13,0 | +0 % | 0,39 | +0 % | 0,43 | -50 % | 17,6 |
| Pro | bez mechanika | reálny rast | 70 % | 12,0 | — | 0,33 | — | 0,88 | — | 9,9 |
| Pro | M1: 10 / 10 / 20 | reálny rast | 70 % | 11,5 | -4 % | 0,33 | -0 % | 0,76 | -14 % | 4,3 |
| Pro | M1: 10 / 10 / 20 | 100 % | 100 % | 11,3 | -6 % | 0,33 | -0 % | 0,70 | -21 % | 3,0 |
| Pro | M2: 20 / 20 / 35 | reálny rast | 70 % | 10,8 | -10 % | 0,33 | -0 % | 0,66 | -25 % | 2,2 |
| Pro | M2: 20 / 20 / 35 | 100 % | 100 % | 10,2 | -15 % | 0,33 | -0 % | 0,56 | -36 % | 1,0 |
| Pro | M3: 30 / 30 / 50 | reálny rast | 70 % | 10,1 | -16 % | 0,33 | -0 % | 0,56 | -37 % | 1,3 |
| Pro | M3: 30 / 30 / 50 | 100 % | 100 % | 9,0 | -25 % | 0,31 | -6 % | 0,42 | -52 % | 0,1 |
| Pro | len technické 30 | reálny rast | 70 % | 10,1 | -16 % | 0,33 | +0 % | 0,86 | -2 % | 1,3 |
| Pro | len technické 30 | 100 % | 100 % | 9,0 | -25 % | 0,33 | +0 % | 0,85 | -4 % | 0,1 |
| Pro | len trvalé 30 | reálny rast | 70 % | 12,0 | +0 % | 0,33 | -0 % | 0,88 | -0 % | 9,9 |
| Pro | len trvalé 30 | 100 % | 100 % | 12,0 | +0 % | 0,29 | -12 % | 0,88 | -0 % | 9,9 |
| Pro | len poruchy 50 | reálny rast | 70 % | 12,0 | +0 % | 0,33 | +0 % | 0,58 | -35 % | 9,9 |
| Pro | len poruchy 50 | 100 % | 100 % | 12,0 | +0 % | 0,33 | +0 % | 0,44 | -50 % | 9,9 |
| Elite | bez mechanika | reálny rast | 70 % | 12,9 | — | 0,33 | — | 1,00 | — | 4,2 |
| Elite | M1: 10 / 10 / 20 | reálny rast | 70 % | 12,2 | -5 % | 0,33 | -0 % | 0,86 | -14 % | 2,1 |
| Elite | M1: 10 / 10 / 20 | 100 % | 100 % | 11,9 | -8 % | 0,33 | -0 % | 0,80 | -20 % | 1,2 |
| Elite | M2: 20 / 20 / 35 | reálny rast | 70 % | 11,4 | -11 % | 0,33 | -0 % | 0,75 | -25 % | 0,9 |
| Elite | M2: 20 / 20 / 35 | 100 % | 100 % | 10,7 | -17 % | 0,33 | -0 % | 0,64 | -36 % | 0,1 |
| Elite | M3: 30 / 30 / 50 | reálny rast | 70 % | 10,6 | -18 % | 0,33 | -1 % | 0,64 | -36 % | 0,6 |
| Elite | M3: 30 / 30 / 50 | 100 % | 100 % | 9,5 | -26 % | 0,27 | -18 % | 0,48 | -52 % | 0,0 |
| Elite | len technické 30 | reálny rast | 70 % | 10,6 | -18 % | 0,33 | +0 % | 0,99 | -1 % | 0,6 |
| Elite | len technické 30 | 100 % | 100 % | 9,5 | -26 % | 0,34 | +0 % | 0,98 | -2 % | 0,0 |
| Elite | len trvalé 30 | reálny rast | 70 % | 12,9 | -0 % | 0,33 | -1 % | 1,01 | +0 % | 4,1 |
| Elite | len trvalé 30 | 100 % | 100 % | 12,9 | +0 % | 0,26 | -23 % | 1,00 | +0 % | 4,1 |
| Elite | len poruchy 50 | reálny rast | 70 % | 12,9 | +0 % | 0,33 | +0 % | 0,66 | -35 % | 4,2 |
| Elite | len poruchy 50 | 100 % | 100 % | 12,9 | +0 % | 0,33 | +0 % | 0,50 | -50 % | 4,2 |

### B6b. Účinok mechanika podľa skúseností (bonusy M3: 30 / 30 / 50 %)

| Liga | Skúsenosti mechanika | Servisov/sez. | Výmen/sez. | Porúch/sez. | DNF (%) |
|---|---|---|---|---|---|
| Amateur | 0 % | 14,4 | 0,83 | 0,85 | 16,7 |
| Amateur | 25 % | 13,0 | 0,77 | 0,74 | 17,9 |
| Amateur | 50 % | 12,0 | 0,58 | 0,66 | 13,5 |
| Amateur | 75 % | 11,5 | 0,44 | 0,56 | 4,5 |
| Amateur | 100 % | 10,8 | 0,35 | 0,43 | 2,2 |
| Continental | 0 % | 13,0 | 0,39 | 0,85 | 17,6 |
| Continental | 25 % | 12,2 | 0,36 | 0,77 | 12,6 |
| Continental | 50 % | 11,6 | 0,34 | 0,67 | 4,4 |
| Continental | 75 % | 10,9 | 0,33 | 0,54 | 2,3 |
| Continental | 100 % | 9,9 | 0,33 | 0,43 | 0,6 |
| Pro | 0 % | 12,0 | 0,33 | 0,88 | 9,9 |
| Pro | 25 % | 11,5 | 0,33 | 0,77 | 3,7 |
| Pro | 50 % | 10,8 | 0,33 | 0,65 | 2,1 |
| Pro | 75 % | 9,9 | 0,33 | 0,54 | 0,6 |
| Pro | 100 % | 9,0 | 0,31 | 0,42 | 0,1 |
| Elite | 0 % | 12,9 | 0,33 | 1,00 | 4,2 |
| Elite | 25 % | 12,2 | 0,33 | 0,88 | 1,9 |
| Elite | 50 % | 11,3 | 0,33 | 0,75 | 0,4 |
| Elite | 75 % | 10,4 | 0,33 | 0,62 | 0,1 |
| Elite | 100 % | 9,5 | 0,27 | 0,48 | 0,0 |

### B6c. Rast skúseností: mechanik od klubovej sezóny c0 (M3, auto 60 %) – podľa sezóny v lige

| Liga | Hire | S1 | S2 | S3 | S4 | S5 | S6 | Priem. skúsenosti % |
|---|---|---|---|---|---|---|---|---|
| Amateur | real | 11,1 | 12,7 | 12,0 | 11,6 | 11,5 | 11,1 | 70 |
| Amateur | real_c0=3 | 10,0 | 11,7 | 11,2 | 10,5 | 11,4 | 11,3 | 92 |
| Amateur | real_c0=5 | 9,0 | 11,4 | 11,3 | 10,3 | 11,4 | 11,3 | 100 |
| Elite | real | 10,5 | 11,9 | 11,3 | 10,6 | 9,6 | 9,6 | 70 |
| Elite | real_c0=3 | 9,0 | 10,5 | 10,0 | 10,1 | 9,8 | 9,4 | 92 |
| Elite | real_c0=5 | 7,1 | 10,4 | 10,1 | 10,1 | 10,0 | 9,4 | 100 |

### B7. Citlivosť na základné riziko porúch (na komponent a etapu; 1 % je základ)

| Liga | Základ | Porúch/sezónu (servis pred Tour) | Porúch/sezónu (auto 60 %) |
|---|---|---|---|
| Rookie | 0,5 % | 0,36 | 0,37 |
| Rookie | 1,0 % | 0,72 | 0,73 |
| Rookie | 2,0 % | 1,43 | 1,44 |
| Amateur | 0,5 % | 0,40 | 0,42 |
| Amateur | 1,0 % | 0,80 | 0,85 |
| Amateur | 2,0 % | 1,58 | 1,68 |
| Continental | 0,5 % | 0,40 | 0,43 |
| Continental | 1,0 % | 0,79 | 0,85 |
| Continental | 2,0 % | 1,56 | 1,69 |
| Pro | 0,5 % | 0,39 | 0,44 |
| Pro | 1,0 % | 0,77 | 0,88 |
| Pro | 2,0 % | 1,53 | 1,74 |
| Elite | 0,5 % | 0,42 | 0,50 |
| Elite | 1,0 % | 0,83 | 1,00 |
| Elite | 2,0 % | 1,66 | 2,00 |

### B8. Alternatívne ciele opotrebovania (násobok cieľov 90/90/60/60 % pre plášte, brzdy, pohon, kolesá; rám bez zmeny) – DNF (% Tour) / servisov za sezónu

| Liga | Cieľ opotrebovania | Servis pred Tour | Auto 40 % | Auto 50 % | Auto 60 % | Auto 70 % |
|---|---|---|---|---|---|---|
| Rookie | ×1,0 (dohodnuté 90/90/60/60) | 23.9 % / 13.3 | 1.0 % / 16.4 | 1.3 % / 13.7 | 6.4 % / 12.1 | 23.9 % / 10.0 |
| Rookie | ×0,7 (62/62/42/42) | 1.9 % / 13.3 | 0.1 % / 13.1 | 0.8 % / 10.8 | 1.8 % / 8.9 | 5.3 % / 7.7 |
| Rookie | ×0,5 (45/45/30/30) | 0.1 % / 13.3 | 0.1 % / 9.9 | 0.1 % / 8.2 | 0.1 % / 6.9 | 0.9 % / 5.8 |
| Amateur | ×1,0 (dohodnuté 90/90/60/60) | 50.1 % / 13.4 | 0.4 % / 20.0 | 2.2 % / 16.8 | 16.7 % / 14.4 | 36.2 % / 11.0 |
| Amateur | ×0,7 (62/62/42/42) | 28.9 % / 13.3 | 0.0 % / 16.2 | 0.1 % / 12.7 | 2.4 % / 10.9 | 8.2 % / 9.4 |
| Amateur | ×0,5 (45/45/30/30) | 0.5 % / 13.3 | 0.0 % / 12.1 | 0.0 % / 9.9 | 0.0 % / 8.4 | 1.2 % / 7.0 |
| Continental | ×1,0 (dohodnuté 90/90/60/60) | 41.2 % / 13.8 | 0.2 % / 18.8 | 3.2 % / 16.1 | 17.6 % / 13.0 | 29.7 % / 10.7 |
| Continental | ×0,7 (62/62/42/42) | 20.6 % / 13.7 | 0.0 % / 15.0 | 0.0 % / 11.9 | 0.6 % / 10.2 | 3.6 % / 8.8 |
| Continental | ×0,5 (45/45/30/30) | 0.0 % / 13.7 | 0.0 % / 11.5 | 0.0 % / 9.3 | 0.0 % / 7.8 | 0.2 % / 6.7 |
| Pro | ×1,0 (dohodnuté 90/90/60/60) | 40.1 % / 13.8 | 0.0 % / 17.5 | 4.1 % / 14.9 | 9.9 % / 12.0 | 20.7 % / 10.4 |
| Pro | ×0,7 (62/62/42/42) | 15.0 % / 13.8 | 0.0 % / 13.4 | 0.0 % / 11.1 | 0.1 % / 9.4 | 3.4 % / 8.1 |
| Pro | ×0,5 (45/45/30/30) | 0.0 % / 13.8 | 0.0 % / 10.5 | 0.0 % / 8.6 | 0.0 % / 7.1 | 0.0 % / 6.1 |
| Elite | ×1,0 (dohodnuté 90/90/60/60) | 42.8 % / 13.8 | 0.0 % / 19.0 | 0.5 % / 15.4 | 4.2 % / 12.9 | 14.4 % / 10.9 |
| Elite | ×0,7 (62/62/42/42) | 21.2 % / 13.8 | 0.0 % / 14.1 | 0.0 % / 11.6 | 0.0 % / 9.9 | 1.7 % / 8.5 |
| Elite | ×0,5 (45/45/30/30) | 0.0 % / 13.8 | 0.0 % / 11.0 | 0.0 % / 8.9 | 0.0 % / 7.4 | 0.0 % / 6.4 |

### B6d. Mechanik pri rozumnom nastavení auto servisu (hranica 40 %; bonusy pri 100 % skúsenostiach)

| Liga | Bonusy T/P/F (%) | Skúsenosti | Servisov/sez. | Δ | Výmen/sez. | Δ | Porúch/sez. | Δ | DNF (%) |
|---|---|---|---|---|---|---|---|---|---|
| Amateur | bez mechanika | reálny rast | 20,0 | — | 0,85 | — | 0,73 | — | 0,4 |
| Amateur | M2: 20/20/35 | reálny rast | 17,9 | -10 % | 0,71 | -16 % | 0,54 | -26 % | 0,1 |
| Amateur | M2: 20/20/35 | 100 % | 17,1 | -14 % | 0,50 | -41 % | 0,46 | -36 % | 0,0 |
| Amateur | M3: 30/30/50 | reálny rast | 17,0 | -15 % | 0,48 | -43 % | 0,46 | -37 % | 0,1 |
| Amateur | M3: 30/30/50 | 100 % | 15,9 | -21 % | 0,35 | -58 % | 0,35 | -52 % | 0,0 |
| Continental | bez mechanika | reálny rast | 18,8 | — | 0,48 | — | 0,72 | — | 0,2 |
| Continental | M2: 20/20/35 | reálny rast | 17,0 | -9 % | 0,34 | -29 % | 0,54 | -26 % | 0,0 |
| Continental | M2: 20/20/35 | 100 % | 16,3 | -13 % | 0,33 | -30 % | 0,46 | -37 % | 0,0 |
| Continental | M3: 30/30/50 | reálny rast | 16,0 | -15 % | 0,33 | -30 % | 0,46 | -37 % | 0,0 |
| Continental | M3: 30/30/50 | 100 % | 14,6 | -23 % | 0,33 | -30 % | 0,35 | -52 % | 0,0 |
| Pro | bez mechanika | reálny rast | 17,5 | — | 0,33 | — | 0,72 | — | 0,0 |
| Pro | M2: 20/20/35 | reálny rast | 15,9 | -9 % | 0,33 | -0 % | 0,53 | -26 % | 0,0 |
| Pro | M2: 20/20/35 | 100 % | 15,1 | -14 % | 0,33 | -0 % | 0,45 | -37 % | 0,0 |
| Pro | M3: 30/30/50 | reálny rast | 14,6 | -17 % | 0,33 | -0 % | 0,46 | -37 % | 0,0 |
| Pro | M3: 30/30/50 | 100 % | 12,9 | -26 % | 0,31 | -6 % | 0,35 | -51 % | 0,0 |
| Elite | bez mechanika | reálny rast | 19,0 | — | 0,34 | — | 0,82 | — | 0,0 |
| Elite | M2: 20/20/35 | reálny rast | 16,6 | -12 % | 0,33 | -1 % | 0,61 | -25 % | 0,0 |
| Elite | M2: 20/20/35 | 100 % | 15,4 | -19 % | 0,33 | -1 % | 0,53 | -36 % | 0,0 |
| Elite | M3: 30/30/50 | reálny rast | 15,3 | -20 % | 0,33 | -1 % | 0,53 | -36 % | 0,0 |
| Elite | M3: 30/30/50 | 100 % | 13,6 | -28 % | 0,27 | -18 % | 0,40 | -51 % | 0,0 |

### B9. Zostup: čo sa stane so životnosťou pri automatickom znížení úrovne (Pro L8 → Amateur L4) – dva možné výklady

| Životnosť | Komponent | Spotrebované na L8 | Zostáva (Tour) | A) zachová sa absolútna zostávajúca životnosť (max. kapacita L4) | B) zachová sa pomerná zostávajúca životnosť |
|---|---|---|---|---|---|
| krátka | Rám | 25 % | 20.0 | 20.0 (100 % novej kapacity) | 15.0 (75 %) |
| krátka | Rám | 50 % | 13.3 | 13.3 (67 % novej kapacity) | 10.0 (50 %) |
| krátka | Rám | 75 % | 6.7 | 6.7 (33 % novej kapacity) | 5.0 (25 %) |
| krátka | Plášte | 25 % | 4.0 | 4.0 (100 % novej kapacity) | 3.0 (75 %) |
| krátka | Plášte | 50 % | 2.7 | 2.7 (67 % novej kapacity) | 2.0 (50 %) |
| krátka | Plášte | 75 % | 1.3 | 1.3 (33 % novej kapacity) | 1.0 (25 %) |
| stredná | Rám | 25 % | 57.5 | 50.0 (100 % novej kapacity) | 37.5 (75 %) |
| stredná | Rám | 50 % | 38.3 | 38.3 (77 % novej kapacity) | 25.0 (50 %) |
| stredná | Rám | 75 % | 19.2 | 19.2 (38 % novej kapacity) | 12.5 (25 %) |
| stredná | Plášte | 25 % | 11.5 | 10.0 (100 % novej kapacity) | 7.5 (75 %) |
| stredná | Plášte | 50 % | 7.7 | 7.7 (77 % novej kapacity) | 5.0 (50 %) |
| stredná | Plášte | 75 % | 3.8 | 3.8 (38 % novej kapacity) | 2.5 (25 %) |
| dlhá | Rám | 25 % | 150.0 | 120.0 (100 % novej kapacity) | 90.0 (75 %) |
| dlhá | Rám | 50 % | 100.0 | 100.0 (83 % novej kapacity) | 60.0 (50 %) |
| dlhá | Rám | 75 % | 50.0 | 50.0 (42 % novej kapacity) | 30.0 (25 %) |
| dlhá | Plášte | 25 % | 30.0 | 24.0 (100 % novej kapacity) | 18.0 (75 %) |
| dlhá | Plášte | 50 % | 20.0 | 20.0 (83 % novej kapacity) | 12.0 (50 %) |
| dlhá | Plášte | 75 % | 10.0 | 10.0 (42 % novej kapacity) | 6.0 (25 %) |
