# Tabuľky simulácie bicyklov v0.2.8 (generované skriptom analyze2.py)

Model: sezóna = 5 Tour, komponenty na úrovni ligového stropu (ak nie je uvedené inak), technické opotrebovanie podľa pôvodných cieľov 30/60/90/90/60 %, zníženie opotrebovania pri L10 na 0,65, kandidátske bonusy mechanika 20/20/35 % pri 100 % skúseností (lineárne podľa skúseností), 2 000 manažérov × 12 sezón na konfiguráciu, ustálený stav (kusy začínajú v náhodnom veku), rovnaké náhodné vstupy vo všetkých variantoch. Pozn.: „Tour“ je vždy Tour danej ligy (Rookie 3 etapy, Amateur–Pro 4, Elite 5 podľa kódu; Northern Crown a Silver Horizon majú v dátach len 3 etapy).

## T0. Záťaž Tour podľa ligy (štandardná Tour = Rookie, 3 etapy, priemer 5 Tour = 1,00)

| Liga | Priem. km Tour | Rám (priem. / najnáročnejšia) | Kolesá (priem. / najnáročnejšia) | Plášte (priem. / najnáročnejšia) | Brzdy (priem. / najnáročnejšia) | Pohon (priem. / najnáročnejšia) |
|---|---|---|---|---|---|---|
| Rookie | 402 | 1,00 / 1,18 | 1,00 / 1,19 | 1,00 / 1,24 | 1,00 / 1,72 | 1,00 / 1,26 |
| Amateur | 504 | 1,26 / 1,61 | 1,26 / 1,62 | 1,28 / 1,72 | 1,49 / 2,69 | 1,29 / 1,75 |
| Continental | 504 | 1,26 / 1,61 | 1,26 / 1,62 | 1,28 / 1,72 | 1,49 / 2,69 | 1,29 / 1,75 |
| Pro | 504 | 1,26 / 1,61 | 1,26 / 1,62 | 1,28 / 1,72 | 1,49 / 2,69 | 1,29 / 1,75 |
| Elite | 572 | 1,43 / 1,93 | 1,43 / 1,94 | 1,46 / 2,02 | 1,77 / 2,91 | 1,47 / 2,04 |

Technické opotrebovanie jednej Tour bez servisu na úrovni 1 (%, bez šumu) – Rookie, 3 etapy:

| Tour | Rám | Kolesá | Plášte | Brzdy | Pohon |
|---|---|---|---|---|---|
| Danube Tour | 33 | 66 | 98 | 87 | 65 |
| Coastal Tour | 25 | 51 | 74 | 54 | 47 |
| Highlands Tour | 36 | 71 | 111 | 155 | 76 |
| Northern Crown Tour | 29 | 57 | 86 | 79 | 58 |
| Silver Horizon Tour | 27 | 54 | 81 | 76 | 55 |

## T1. Životnosť komponentov podľa úrovne 1–10

Kapacita životnosti je funkcia komponentu a jeho úrovne (nie ligy). Stĺpec „kapacita“ = v štandardných Tour (záťaž, ktorú kus unesie; 1 = Rookie 3-etapová Tour). Stĺpce líg = **skutočný priemerný vek kusu v Tour danej ligy** pri úrovni (bez mechanika, starostlivý manažér, politika `predict`) – úroveň vyššia než ligový strop v lige neexistuje („–“). Pri zostupe sa kus nahradí kusom nižšej úrovne so zachovanými percentami, takže „–“ je len pozn. o dostupnosti.

### Rám

| Úroveň | Kapacita (štand. Tour) | Rookie (Tour) | Amateur (Tour) | Continental (Tour) | Pro (Tour) | Elite (Tour) |
|---|---|---|---|---|---|---|
| 1 | 6,03 | 5,1 | 4,1 | 4,1 | 4,1 | 3,9 |
| 2 | 7,29 | 6,3 | 5,1 | 5,1 | 5,1 | 4,7 |
| 3 | 8,55 | – | 5,8 | 5,8 | 5,8 | 5,1 |
| 4 | 9,81 | – | 6,7 | 6,7 | 6,7 | 5,9 |
| 5 | 10,09 | – | – | 6,9 | 6,9 | 6,1 |
| 6 | 10,38 | – | – | 7,1 | 7,1 | 6,2 |
| 7 | 10,67 | – | – | – | 7,3 | 6,4 |
| 8 | 10,96 | – | – | – | 7,5 | 6,6 |
| 9 | 12,02 | – | – | – | – | 7,3 |
| 10 | 13,09 | – | – | – | – | 7,9 |

### Kolesá

| Úroveň | Kapacita (štand. Tour) | Rookie (Tour) | Amateur (Tour) | Continental (Tour) | Pro (Tour) | Elite (Tour) |
|---|---|---|---|---|---|---|
| 1 | 4,98 | 4,1 | 3,3 | 3,3 | 3,3 | 3,1 |
| 2 | 5,94 | 5,0 | 4,0 | 4,0 | 4,0 | 3,8 |
| 3 | 6,90 | – | 4,7 | 4,7 | 4,7 | 4,0 |
| 4 | 7,86 | – | 5,3 | 5,3 | 5,3 | 4,7 |
| 5 | 8,07 | – | – | 5,5 | 5,5 | 4,7 |
| 6 | 8,28 | – | – | 5,7 | 5,7 | 4,9 |
| 7 | 8,56 | – | – | – | 5,8 | 5,1 |
| 8 | 8,84 | – | – | – | 6,0 | 5,2 |
| 9 | 9,75 | – | – | – | – | 5,8 |
| 10 | 10,65 | – | – | – | – | 6,3 |

### Plášte

| Úroveň | Kapacita (štand. Tour) | Rookie (Tour) | Amateur (Tour) | Continental (Tour) | Pro (Tour) | Elite (Tour) |
|---|---|---|---|---|---|---|
| 1 | 1,49 | 1,0 | 1,0 | 1,0 | 1,0 | 1,0 |
| 2 | 1,52 | 1,0 | 1,0 | 1,0 | 1,0 | 1,0 |
| 3 | 2,06 | – | 1,1 | 1,1 | 1,1 | 1,1 |
| 4 | 2,10 | – | 1,1 | 1,1 | 1,1 | 1,1 |
| 5 | 2,15 | – | – | 1,1 | 1,1 | 1,1 |
| 6 | 2,19 | – | – | 1,1 | 1,1 | 1,1 |
| 7 | 2,23 | – | – | – | 1,1 | 1,1 |
| 8 | 2,28 | – | – | – | 1,2 | 1,1 |
| 9 | 2,43 | – | – | – | – | 1,1 |
| 10 | 2,67 | – | – | – | – | 1,2 |

### Brzdy

| Úroveň | Kapacita (štand. Tour) | Rookie (Tour) | Amateur (Tour) | Continental (Tour) | Pro (Tour) | Elite (Tour) |
|---|---|---|---|---|---|---|
| 1 | 2,06 | 1,5 | 1,2 | 1,2 | 1,2 | 1,1 |
| 2 | 2,64 | 1,9 | 1,3 | 1,3 | 1,3 | 1,3 |
| 3 | 3,38 | – | 1,6 | 1,6 | 1,6 | 1,4 |
| 4 | 4,12 | – | 2,1 | 2,1 | 2,1 | 1,6 |
| 5 | 4,26 | – | – | 2,2 | 2,2 | 1,7 |
| 6 | 4,39 | – | – | 2,2 | 2,2 | 1,7 |
| 7 | 4,54 | – | – | – | 2,2 | 1,9 |
| 8 | 4,68 | – | – | – | 2,3 | 1,9 |
| 9 | 5,22 | – | – | – | – | 2,2 |
| 10 | 5,75 | – | – | – | – | 2,4 |

### Pohon

| Úroveň | Kapacita (štand. Tour) | Rookie (Tour) | Amateur (Tour) | Continental (Tour) | Pro (Tour) | Elite (Tour) |
|---|---|---|---|---|---|---|
| 1 | 3,05 | 2,3 | 1,8 | 1,8 | 1,8 | 1,5 |
| 2 | 3,75 | 3,0 | 2,2 | 2,2 | 2,2 | 2,1 |
| 3 | 4,45 | – | 2,7 | 2,7 | 2,7 | 2,3 |
| 4 | 5,15 | – | 3,2 | 3,2 | 3,2 | 2,8 |
| 5 | 5,34 | – | – | 3,3 | 3,3 | 2,9 |
| 6 | 5,52 | – | – | 3,5 | 3,5 | 3,0 |
| 7 | 5,65 | – | – | – | 3,6 | 3,1 |
| 8 | 5,78 | – | – | – | 3,7 | 3,2 |
| 9 | 6,44 | – | – | – | – | 3,5 |
| 10 | 7,09 | – | – | – | – | 4,0 |

### T1b. Životnosť pri ligovom strope s mechanikom (priemerný vek kusu v Tour ligy)

| Liga | Mechanik | Rám (Tour) | Kolesá (Tour) | Plášte (Tour) | Brzdy (Tour) | Pohon (Tour) | Rám (km) |
|---|---|---|---|---|---|---|---|
| Rookie | bez mechanika | 6,3 | 5,0 | 1,0 | 1,9 | 3,0 | 2554 |
| Amateur | bez mechanika | 6,7 | 5,3 | 1,1 | 2,1 | 3,2 | 3390 |
| Amateur | mechanik 50 % | 7,5 | 5,9 | 1,2 | 2,2 | 3,7 | 3768 |
| Amateur | mechanik 100 % | 8,4 | 6,7 | 1,3 | 2,7 | 4,1 | 4240 |
| Continental | bez mechanika | 7,1 | 5,7 | 1,1 | 2,2 | 3,5 | 3594 |
| Continental | mechanik 50 % | 7,9 | 6,3 | 1,2 | 2,5 | 3,9 | 3987 |
| Continental | mechanik 100 % | 8,9 | 7,1 | 1,5 | 2,8 | 4,6 | 4490 |
| Pro | bez mechanika | 7,5 | 6,0 | 1,2 | 2,3 | 3,7 | 3787 |
| Pro | mechanik 50 % | 8,4 | 6,7 | 1,3 | 2,7 | 4,1 | 4216 |
| Pro | mechanik 100 % | 9,4 | 7,6 | 1,6 | 3,1 | 4,7 | 4722 |
| Elite | bez mechanika | 7,9 | 6,3 | 1,2 | 2,4 | 4,0 | 4524 |
| Elite | mechanik 50 % | 8,8 | 7,1 | 1,4 | 2,8 | 4,6 | 5016 |
| Elite | mechanik 100 % | 9,8 | 8,0 | 1,6 | 3,2 | 5,1 | 5629 |

Cieľ (schválené): plášte ≈ 1, brzdy 2–3, pohon 3–5, kolesá 5–8, rám 6–10 Tour; najodolnejší kus s mechanikom ≈ 10 Tour (≈ 2 sezóny).

## T2. Priemerný počet servisov a výmen komponentu za sezónu (5 Tour), ligový strop, bez mechanika

Servis = jedna obnova technického stavu jedného komponentu (nie návšteva). Politika: automatický servis `predict` (komponent sa obnoví pred etapou, ak by ho očakávané opotrebovanie nasledujúcej etapy ×1,3 dostalo nad 100 %).

| Liga | Servis Rám | Servis Kolesá | Servis Plášte | Servis Brzdy | Servis Pohon | Servisov spolu | Návštev servisu | Výmen Rám | Výmen Kolesá | Výmen Plášte | Výmen Brzdy | Výmen Pohon | Výmen spolu | Porúch |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| Rookie | 1,2 | 2,9 | 1,7 | 3,3 | 2,5 | 11,7 | 7,7 | 0,74 | 0,95 | 4,97 | 2,63 | 1,61 | 10,91 | 1,42 |
| Amateur | 1,4 | 3,3 | 3,5 | 5,8 | 3,1 | 17,1 | 10,2 | 0,69 | 0,89 | 4,49 | 2,32 | 1,48 | 9,88 | 1,68 |
| Continental | 1,3 | 3,1 | 3,0 | 5,7 | 2,7 | 15,9 | 9,8 | 0,65 | 0,83 | 4,44 | 2,22 | 1,38 | 9,52 | 1,66 |
| Pro | 1,2 | 2,6 | 2,8 | 5,6 | 2,5 | 14,6 | 9,0 | 0,61 | 0,78 | 4,22 | 2,12 | 1,28 | 9,02 | 1,67 |
| Elite | 1,1 | 2,8 | 3,1 | 6,3 | 2,4 | 15,8 | 10,3 | 0,58 | 0,74 | 4,16 | 2,03 | 1,20 | 8,71 | 1,95 |

### T2b. Nový manažér (všetko nové L1, bez mechanika, `predict`) – prvé sezóny

| Liga | Servis Rám | Servis Kolesá | Servis Plášte | Servis Brzdy | Servis Pohon | Servisov spolu | Výmen Rám | Výmen Kolesá | Výmen Plášte | Výmen Brzdy | Výmen Pohon | Výmen spolu | DNF |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| Rookie | 0,9 | 2,9 | 2,0 | 2,8 | 2,3 | 10,9 | 0,90 | 1,13 | 4,92 | 3,17 | 2,04 | 12,15 | 3,9 % |
| Amateur | 1,2 | 3,7 | 3,4 | 4,7 | 2,8 | 15,8 | 1,12 | 1,40 | 4,95 | 4,12 | 2,67 | 14,27 | 38,2 % |
| Continental | 1,2 | 3,7 | 3,4 | 4,7 | 2,8 | 15,8 | 1,12 | 1,40 | 4,95 | 4,12 | 2,67 | 14,27 | 38,2 % |
| Pro | 1,2 | 3,7 | 3,4 | 4,7 | 2,8 | 15,8 | 1,12 | 1,40 | 4,95 | 4,12 | 2,67 | 14,27 | 38,2 % |
| Elite | 1,2 | 3,8 | 3,5 | 4,5 | 2,8 | 15,8 | 1,19 | 1,52 | 4,97 | 4,47 | 3,19 | 15,33 | 58,9 % |

### T2c. Úroveň všetkých komponentov L1…strop – výmeny za sezónu (spolu) a DNF

| Liga | Úroveň | Servisov/sez. | Výmen/sez. | DNF spolu | z toho technické opotrebovanie | z toho životnosť | z toho brzdy (opotr.) | najčastejší komponent (životnosť) |
|---|---|---|---|---|---|---|---|---|
| Rookie | 1 | 10,9 | 12,39 | 3,9 % | 3,6 % | 0,3 % | 3,6 % | 0,1 % |
| Rookie | 2 | 11,7 | 10,91 | 2,2 % | 2,0 % | 0,3 % | 1,9 % | 0,1 % |
| Amateur | 1 | 15,8 | 14,47 | 38,2 % | 3,6 % | 34,5 % | 3,6 % | 33,9 % |
| Amateur | 2 | 16,3 | 13,05 | 36,2 % | 2,0 % | 34,2 % | 2,0 % | 34,1 % |
| Amateur | 3 | 17,3 | 11,12 | 1,8 % | 1,6 % | 0,2 % | 1,6 % | 0,1 % |
| Amateur | 4 | 17,1 | 9,88 | 0,6 % | 0,4 % | 0,2 % | 0,4 % | 0,1 % |
| Continental | 1 | 15,8 | 14,47 | 38,2 % | 3,6 % | 34,5 % | 3,6 % | 33,9 % |
| Continental | 2 | 16,3 | 13,05 | 36,2 % | 2,0 % | 34,2 % | 2,0 % | 34,1 % |
| Continental | 3 | 17,3 | 11,12 | 1,8 % | 1,6 % | 0,2 % | 1,6 % | 0,1 % |
| Continental | 4 | 17,1 | 9,88 | 0,6 % | 0,4 % | 0,2 % | 0,4 % | 0,1 % |
| Continental | 5 | 16,5 | 9,69 | 0,2 % | 0,0 % | 0,2 % | 0,0 % | 0,1 % |
| Continental | 6 | 15,9 | 9,52 | 0,1 % | 0,0 % | 0,1 % | 0,0 % | 0,1 % |
| Pro | 1 | 15,8 | 14,47 | 38,2 % | 3,6 % | 34,5 % | 3,6 % | 33,9 % |
| Pro | 2 | 16,3 | 13,05 | 36,2 % | 2,0 % | 34,2 % | 2,0 % | 34,1 % |
| Pro | 3 | 17,3 | 11,12 | 1,8 % | 1,6 % | 0,2 % | 1,6 % | 0,1 % |
| Pro | 4 | 17,1 | 9,88 | 0,6 % | 0,4 % | 0,2 % | 0,4 % | 0,1 % |
| Pro | 5 | 16,5 | 9,69 | 0,2 % | 0,0 % | 0,2 % | 0,0 % | 0,1 % |
| Pro | 6 | 15,9 | 9,52 | 0,1 % | 0,0 % | 0,1 % | 0,0 % | 0,1 % |
| Pro | 7 | 15,2 | 9,31 | 0,2 % | 0,0 % | 0,2 % | 0,0 % | 0,1 % |
| Pro | 8 | 14,6 | 9,02 | 0,3 % | 0,0 % | 0,3 % | 0,0 % | 0,2 % |
| Elite | 1 | 15,8 | 15,52 | 58,9 % | 3,6 % | 55,2 % | 3,6 % | 54,8 % |
| Elite | 2 | 16,9 | 13,39 | 57,7 % | 2,0 % | 55,7 % | 2,0 % | 55,6 % |
| Elite | 3 | 20,0 | 12,35 | 8,7 % | 1,6 % | 7,1 % | 1,6 % | 7,1 % |
| Elite | 4 | 19,4 | 11,00 | 4,9 % | 0,4 % | 4,5 % | 0,4 % | 4,4 % |
| Elite | 5 | 18,6 | 10,84 | 2,4 % | 0,0 % | 2,4 % | 0,0 % | 2,3 % |
| Elite | 6 | 18,0 | 10,64 | 1,1 % | 0,0 % | 1,1 % | 0,0 % | 1,0 % |
| Elite | 7 | 17,5 | 10,35 | 0,5 % | 0,0 % | 0,5 % | 0,0 % | 0,3 % |
| Elite | 8 | 17,0 | 10,13 | 0,3 % | 0,0 % | 0,2 % | 0,0 % | 0,1 % |
| Elite | 9 | 16,7 | 9,53 | 0,1 % | 0,0 % | 0,1 % | 0,0 % | 0,1 % |
| Elite | 10 | 15,8 | 8,71 | 0,2 % | 0,0 % | 0,2 % | 0,0 % | 0,1 % |

## T3. Bez mechanika vs. mechanik 50 % a 100 % skúseností (bonusy 20/20/35 % pri 100 %)

„real“ = skutočný rast skúseností podľa simulácie trénera (najatý od 1. klubovej sezóny; priemerné skúsenosti v stĺpci).

### Politika: automatický servis `predict` (×1,3)

| Liga | Mechanik | Servisov/sez. | Δ | Výmen/sez. | Δ | Porúch/sez. | Δ | DNF | technické opotr. | životnosť |
|---|---|---|---|---|---|---|---|---|---|---|
| Amateur | bez mechanika | 17,1 | — | 9,88 | — | 1,68 | — | 0,6 % | 0,4 % | 0,2 % |
| Amateur | 50 % | 16,0 | -6 % | 8,94 | -9 % | 1,38 | -18 % | 0,3 % | 0,0 % | 0,3 % |
| Amateur | 100 % | 14,6 | -14 % | 7,85 | -21 % | 1,10 | -34 % | 0,3 % | 0,0 % | 0,3 % |
| Amateur | real (ø 85 %) | 15,0 | -12 % | 8,19 | -17 % | 1,18 | -30 % | 0,2 % | 0,0 % | 0,2 % |
| Continental | bez mechanika | 15,9 | — | 9,52 | — | 1,66 | — | 0,1 % | 0,0 % | 0,1 % |
| Continental | 50 % | 15,0 | -6 % | 8,45 | -11 % | 1,38 | -17 % | 0,2 % | 0,0 % | 0,2 % |
| Continental | 100 % | 13,4 | -16 % | 7,26 | -24 % | 1,10 | -34 % | 0,3 % | 0,0 % | 0,3 % |
| Continental | real (ø 85 %) | 13,8 | -13 % | 7,62 | -20 % | 1,19 | -29 % | 0,3 % | 0,0 % | 0,3 % |
| Pro | bez mechanika | 14,6 | — | 9,02 | — | 1,67 | — | 0,3 % | 0,0 % | 0,3 % |
| Pro | 50 % | 13,8 | -6 % | 8,07 | -10 % | 1,38 | -18 % | 0,2 % | 0,0 % | 0,2 % |
| Pro | 100 % | 11,7 | -20 % | 6,76 | -25 % | 1,11 | -33 % | 0,2 % | 0,0 % | 0,2 % |
| Pro | real (ø 85 %) | 12,3 | -16 % | 7,12 | -21 % | 1,19 | -29 % | 0,3 % | 0,0 % | 0,3 % |
| Elite | bez mechanika | 15,8 | — | 8,71 | — | 1,95 | — | 0,2 % | 0,0 % | 0,2 % |
| Elite | 50 % | 14,0 | -12 % | 7,38 | -15 % | 1,68 | -14 % | 0,2 % | 0,0 % | 0,2 % |
| Elite | 100 % | 11,6 | -27 % | 6,54 | -25 % | 1,33 | -32 % | 0,1 % | 0,0 % | 0,1 % |
| Elite | real (ø 85 %) | 12,3 | -22 % | 6,82 | -22 % | 1,42 | -27 % | 0,1 % | 0,0 % | 0,1 % |

### Politika: automatický servis podľa hranice 40 %

| Liga | Mechanik | Servisov/sez. | Δ | Výmen/sez. | Δ | Porúch/sez. | Δ | DNF | technické opotr. | životnosť |
|---|---|---|---|---|---|---|---|---|---|---|
| Amateur | bez mechanika | 28,9 | — | 9,86 | — | 1,18 | — | 8,5 % | 8,3 % | 0,2 % |
| Amateur | 50 % | 26,6 | -8 % | 8,91 | -10 % | 0,97 | -18 % | 2,2 % | 2,0 % | 0,3 % |
| Amateur | 100 % | 24,8 | -14 % | 7,82 | -21 % | 0,75 | -36 % | 1,2 % | 0,9 % | 0,3 % |
| Amateur | real (ø 85 %) | 25,3 | -12 % | 8,16 | -17 % | 0,82 | -30 % | 1,5 % | 1,3 % | 0,2 % |
| Continental | bez mechanika | 26,8 | — | 9,50 | — | 1,17 | — | 2,6 % | 2,4 % | 0,1 % |
| Continental | 50 % | 24,8 | -7 % | 8,43 | -11 % | 0,96 | -18 % | 0,8 % | 0,6 % | 0,2 % |
| Continental | 100 % | 23,7 | -11 % | 7,20 | -24 % | 0,74 | -37 % | 2,3 % | 2,1 % | 0,2 % |
| Continental | real (ø 85 %) | 24,1 | -10 % | 7,56 | -20 % | 0,81 | -31 % | 2,0 % | 1,8 % | 0,2 % |
| Pro | bez mechanika | 24,7 | — | 9,00 | — | 1,16 | — | 0,9 % | 0,5 % | 0,3 % |
| Pro | 50 % | 23,3 | -6 % | 8,00 | -11 % | 0,94 | -19 % | 2,1 % | 2,0 % | 0,2 % |
| Pro | 100 % | 22,1 | -10 % | 6,74 | -25 % | 0,74 | -36 % | 0,9 % | 0,7 % | 0,2 % |
| Pro | real (ø 85 %) | 22,6 | -9 % | 7,09 | -21 % | 0,80 | -31 % | 1,2 % | 1,0 % | 0,2 % |
| Elite | bez mechanika | 28,9 | — | 8,65 | — | 1,31 | — | 2,0 % | 1,8 % | 0,2 % |
| Elite | 50 % | 26,7 | -8 % | 7,37 | -15 % | 1,08 | -18 % | 0,9 % | 0,7 % | 0,2 % |
| Elite | 100 % | 23,7 | -18 % | 6,54 | -24 % | 0,86 | -34 % | 0,1 % | 0,0 % | 0,1 % |
| Elite | real (ø 85 %) | 24,6 | -15 % | 6,82 | -21 % | 0,93 | -29 % | 0,3 % | 0,2 % | 0,1 % |

### T3b. Servisy a výmeny po komponentoch (predict ×1,3)

| Liga | Mechanik | Servis Rám | Servis Kolesá | Servis Plášte | Servis Brzdy | Servis Pohon | Výmen Rám | Výmen Kolesá | Výmen Plášte | Výmen Brzdy | Výmen Pohon |
|---|---|---|---|---|---|---|---|---|---|---|---|
| Amateur | bez | 1,4 | 3,3 | 3,5 | 5,8 | 3,1 | 0,69 | 0,89 | 4,49 | 2,32 | 1,48 |
| Amateur | 50 % | 1,2 | 3,1 | 3,2 | 5,8 | 2,7 | 0,62 | 0,79 | 4,05 | 2,17 | 1,30 |
| Amateur | 100 % | 1,1 | 2,7 | 2,9 | 5,6 | 2,4 | 0,54 | 0,69 | 3,65 | 1,80 | 1,16 |
| Continental | bez | 1,3 | 3,1 | 3,0 | 5,7 | 2,7 | 0,65 | 0,83 | 4,44 | 2,22 | 1,38 |
| Continental | 50 % | 1,1 | 2,7 | 3,0 | 5,7 | 2,4 | 0,58 | 0,74 | 3,94 | 1,97 | 1,22 |
| Continental | 100 % | 1,0 | 2,4 | 2,6 | 5,3 | 2,1 | 0,51 | 0,65 | 3,35 | 1,74 | 1,01 |
| Pro | bez | 1,2 | 2,6 | 2,8 | 5,6 | 2,5 | 0,61 | 0,78 | 4,22 | 2,12 | 1,28 |
| Pro | 50 % | 1,1 | 2,4 | 2,7 | 5,4 | 2,3 | 0,55 | 0,69 | 3,88 | 1,79 | 1,16 |
| Pro | 100 % | 0,9 | 2,1 | 2,0 | 4,7 | 2,0 | 0,49 | 0,61 | 3,12 | 1,55 | 0,99 |
| Elite | bez | 1,1 | 2,8 | 3,1 | 6,3 | 2,4 | 0,58 | 0,74 | 4,16 | 2,03 | 1,20 |
| Elite | 50 % | 1,0 | 2,4 | 2,5 | 5,9 | 2,1 | 0,52 | 0,65 | 3,48 | 1,72 | 1,00 |
| Elite | 100 % | 0,9 | 2,2 | 2,1 | 4,6 | 1,9 | 0,46 | 0,58 | 3,06 | 1,51 | 0,93 |

## T4. Pravdepodobnosť DNF: technické opotrebovanie vs. vyčerpanie životnosti (podiel Tour, bez mechanika, ligový strop)

Súčet nemusí presne sedieť (jedna Tour má najviac jedno DNF; pripisuje sa príčine, ktorá nastala prvá).

| Liga | Politika servisu | DNF spolu | technické opotrebovanie | vyčerpanie životnosti | Servisov/sez. | Návštev servisu/sez. |
|---|---|---|---|---|---|---|
| Rookie | servis len pred Tour | 23,5 % | 23,3 % | 0,2 % | 14,1 | 4,9 |
| Rookie | servis všetkého medzi etapami | 2,2 % | 1,9 % | 0,3 % | 63,8 | 14,9 |
| Rookie | auto 30 % | 2,2 % | 1,9 % | 0,3 % | 28,7 | 11,3 |
| Rookie | auto 40 % | 2,2 % | 1,9 % | 0,3 % | 22,6 | 9,2 |
| Rookie | auto 50 % | 2,5 % | 2,3 % | 0,3 % | 18,7 | 9,1 |
| Rookie | auto 60 % | 10,1 % | 9,8 % | 0,2 % | 16,3 | 9,0 |
| Rookie | auto 70 % | 21,6 % | 21,4 % | 0,2 % | 11,8 | 8,1 |
| Rookie | predict ×1,2 | 2,5 % | 2,2 % | 0,3 % | 11,2 | 7,4 |
| Rookie | predict ×1,3 | 2,2 % | 2,0 % | 0,3 % | 11,7 | 7,7 |
| Rookie | predict ×1,4 | 2,2 % | 1,9 % | 0,3 % | 12,2 | 8,0 |
| Amateur | servis len pred Tour | 49,5 % | 49,3 % | 0,1 % | 15,7 | 4,9 |
| Amateur | servis všetkého medzi etapami | 0,6 % | 0,4 % | 0,2 % | 79,8 | 17,9 |
| Amateur | auto 30 % | 8,2 % | 8,0 % | 0,2 % | 34,4 | 13,5 |
| Amateur | auto 40 % | 8,5 % | 8,3 % | 0,2 % | 28,9 | 12,2 |
| Amateur | auto 50 % | 9,1 % | 8,9 % | 0,2 % | 23,8 | 11,9 |
| Amateur | auto 60 % | 19,5 % | 19,3 % | 0,2 % | 19,1 | 10,7 |
| Amateur | auto 70 % | 31,0 % | 30,8 % | 0,2 % | 13,9 | 9,5 |
| Amateur | predict ×1,2 | 0,9 % | 0,7 % | 0,2 % | 16,6 | 10,2 |
| Amateur | predict ×1,3 | 0,6 % | 0,4 % | 0,2 % | 17,1 | 10,2 |
| Amateur | predict ×1,4 | 0,6 % | 0,4 % | 0,2 % | 17,8 | 10,3 |
| Continental | servis len pred Tour | 41,1 % | 40,9 % | 0,2 % | 16,0 | 4,9 |
| Continental | servis všetkého medzi etapami | 0,1 % | 0,0 % | 0,1 % | 80,2 | 17,9 |
| Continental | auto 30 % | 1,8 % | 1,7 % | 0,1 % | 32,5 | 13,0 |
| Continental | auto 40 % | 2,6 % | 2,4 % | 0,1 % | 26,8 | 12,5 |
| Continental | auto 50 % | 8,5 % | 8,3 % | 0,2 % | 22,1 | 11,4 |
| Continental | auto 60 % | 21,0 % | 20,7 % | 0,3 % | 16,4 | 10,1 |
| Continental | auto 70 % | 32,8 % | 32,6 % | 0,2 % | 12,5 | 8,8 |
| Continental | predict ×1,2 | 0,5 % | 0,3 % | 0,1 % | 15,5 | 9,6 |
| Continental | predict ×1,3 | 0,1 % | 0,0 % | 0,1 % | 15,9 | 9,8 |
| Continental | predict ×1,4 | 0,1 % | 0,0 % | 0,1 % | 16,3 | 10,1 |
| Pro | servis len pred Tour | 40,3 % | 40,0 % | 0,3 % | 16,5 | 4,9 |
| Pro | servis všetkého medzi etapami | 0,3 % | 0,0 % | 0,3 % | 80,7 | 17,9 |
| Pro | auto 30 % | 0,4 % | 0,1 % | 0,3 % | 31,2 | 12,5 |
| Pro | auto 40 % | 0,9 % | 0,5 % | 0,3 % | 24,7 | 12,4 |
| Pro | auto 50 % | 16,2 % | 15,8 % | 0,4 % | 19,6 | 10,9 |
| Pro | auto 60 % | 24,9 % | 24,5 % | 0,4 % | 14,2 | 9,4 |
| Pro | auto 70 % | 37,5 % | 37,2 % | 0,3 % | 11,7 | 8,4 |
| Pro | predict ×1,2 | 0,6 % | 0,2 % | 0,3 % | 14,4 | 8,9 |
| Pro | predict ×1,3 | 0,3 % | 0,0 % | 0,3 % | 14,6 | 9,0 |
| Pro | predict ×1,4 | 0,3 % | 0,0 % | 0,3 % | 15,0 | 9,1 |
| Elite | servis len pred Tour | 42,4 % | 42,2 % | 0,2 % | 17,3 | 4,9 |
| Elite | servis všetkého medzi etapami | 0,2 % | 0,0 % | 0,2 % | 96,0 | 20,9 |
| Elite | auto 30 % | 0,2 % | 0,0 % | 0,2 % | 35,7 | 14,2 |
| Elite | auto 40 % | 2,0 % | 1,8 % | 0,2 % | 28,9 | 14,2 |
| Elite | auto 50 % | 11,3 % | 11,1 % | 0,2 % | 21,1 | 12,0 |
| Elite | auto 60 % | 27,3 % | 27,1 % | 0,2 % | 16,2 | 10,4 |
| Elite | auto 70 % | 31,5 % | 31,3 % | 0,3 % | 13,2 | 9,2 |
| Elite | predict ×1,2 | 0,6 % | 0,4 % | 0,2 % | 15,4 | 10,2 |
| Elite | predict ×1,3 | 0,2 % | 0,0 % | 0,2 % | 15,8 | 10,3 |
| Elite | predict ×1,4 | 0,2 % | 0,0 % | 0,2 % | 16,2 | 10,5 |

### T4b. Pravidlo výmeny pred Tour (rezerva k očakávanej spotrebe životnosti nasledujúcej Tour; `predict` ×1,3, bez mechanika)

| Liga | Rezerva pri výmene | DNF spolu | DNF z vyčerpania životnosti | Výmen/sez. | z toho plášte+brzdy |
|---|---|---|---|---|---|
| Rookie | 0,5 (nedbalý: výmena až keď životnosť nestačí ani na polovicu) | 64,5 % | 63,9 % | 6,84 | 4,45 |
| Rookie | 1,0 (bez rezervy) | 5,9 % | 4,1 % | 10,53 | 7,31 |
| Rookie | 1,1 (starostlivý, základ) | 2,2 % | 0,3 % | 10,91 | 7,60 |
| Rookie | 1,25 (opatrný) | 2,0 % | 0,0 % | 11,23 | 7,83 |
| Amateur | 0,5 (nedbalý: výmena až keď životnosť nestačí ani na polovicu) | 57,9 % | 57,8 % | 6,55 | 4,23 |
| Amateur | 1,0 (bez rezervy) | 3,2 % | 2,8 % | 9,63 | 6,64 |
| Amateur | 1,1 (starostlivý, základ) | 0,6 % | 0,2 % | 9,88 | 6,81 |
| Amateur | 1,25 (opatrný) | 0,4 % | 0,0 % | 10,49 | 7,32 |
| Continental | 0,5 (nedbalý: výmena až keď životnosť nestačí ani na polovicu) | 56,6 % | 56,6 % | 6,22 | 4,03 |
| Continental | 1,0 (bez rezervy) | 3,9 % | 3,9 % | 9,11 | 6,33 |
| Continental | 1,1 (starostlivý, základ) | 0,1 % | 0,1 % | 9,52 | 6,65 |
| Continental | 1,25 (opatrný) | 0,0 % | 0,0 % | 9,83 | 6,86 |
| Pro | 0,5 (nedbalý: výmena až keď životnosť nestačí ani na polovicu) | 53,8 % | 53,8 % | 5,98 | 3,88 |
| Pro | 1,0 (bez rezervy) | 4,4 % | 4,4 % | 8,55 | 5,93 |
| Pro | 1,1 (starostlivý, základ) | 0,3 % | 0,3 % | 9,02 | 6,34 |
| Pro | 1,25 (opatrný) | 0,0 % | 0,0 % | 9,46 | 6,67 |
| Elite | 0,5 (nedbalý: výmena až keď životnosť nestačí ani na polovicu) | 51,6 % | 51,6 % | 5,82 | 3,84 |
| Elite | 1,0 (bez rezervy) | 3,7 % | 3,7 % | 8,30 | 5,82 |
| Elite | 1,1 (starostlivý, základ) | 0,2 % | 0,2 % | 8,71 | 6,19 |
| Elite | 1,25 (opatrný) | 0,0 % | 0,0 % | 9,14 | 6,56 |

### T4c. Zníženie technického opotrebovania na úrovni 10 (násobok oproti L1; ligový strop, `predict` ×1,3)

| Liga | Násobok pri L10 | Servisov/sez. | DNF | Výmen/sez. |
|---|---|---|---|---|
| Rookie | 1,00 | 12,5 | 3,9 % | 10,91 |
| Rookie | 0,80 | 12,1 | 2,8 % | 10,91 |
| Rookie | 0,65 | 11,7 | 2,2 % | 10,91 |
| Rookie | 0,50 | 11,3 | 1,7 % | 10,91 |
| Amateur | 1,00 | 20,0 | 8,0 % | 9,80 |
| Amateur | 0,80 | 18,4 | 2,3 % | 9,86 |
| Amateur | 0,65 | 17,1 | 0,6 % | 9,88 |
| Amateur | 0,50 | 16,3 | 0,2 % | 9,88 |
| Continental | 1,00 | 20,3 | 8,0 % | 9,44 |
| Continental | 0,80 | 17,4 | 0,6 % | 9,51 |
| Continental | 0,65 | 15,9 | 0,1 % | 9,52 |
| Continental | 0,50 | 14,2 | 0,1 % | 9,52 |
| Pro | 1,00 | 20,7 | 8,2 % | 8,94 |
| Pro | 0,80 | 16,9 | 0,3 % | 9,02 |
| Pro | 0,65 | 14,6 | 0,3 % | 9,02 |
| Pro | 0,50 | 11,2 | 0,3 % | 9,02 |
| Elite | 1,00 | 24,6 | 8,4 % | 8,54 |
| Elite | 0,80 | 19,1 | 0,2 % | 8,71 |
| Elite | 0,65 | 15,8 | 0,2 % | 8,71 |
| Elite | 0,50 | 8,8 | 0,2 % | 8,71 |

## T5. Zostup: zachovanie percent (príklad Pro L8 → Amateur L4, stredné opotrebenie)

| Komponent | Spotrebované | Zostáva pred zostupom | Zostáva (štand. Tour) L8 | Zostáva (štand. Tour) po L4 | Zostáva po zostupe |
|---|---|---|---|---|---|
| Rám | 25 % | 75 % | 8,22 | 7,36 | 75 % |
| Rám | 50 % | 50 % | 5,48 | 4,90 | 50 % |
| Rám | 75 % | 25 % | 2,74 | 2,45 | 25 % |
| Plášte | 25 % | 75 % | 1,71 | 1,58 | 75 % |
| Plášte | 50 % | 50 % | 1,14 | 1,05 | 50 % |
| Plášte | 75 % | 25 % | 0,57 | 0,53 | 25 % |
| Brzdy | 25 % | 75 % | 3,51 | 3,09 | 75 % |
| Brzdy | 50 % | 50 % | 2,34 | 2,06 | 50 % |
| Brzdy | 75 % | 25 % | 1,17 | 1,03 | 25 % |

Technické opotrebovanie sa pri zostupe tiež zachová v percentách (komponent so 40 % opotrebovania ostane na 40 %).
