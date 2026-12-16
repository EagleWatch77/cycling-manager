# Záver návrhu bicyklov a mechanika – cielené testy v0.2.9 a finálne parametre

Stav: 2026-12-16 · iba izolovaná simulácia (`wear2.ts` s `BRAKE_DESC=6 LIFE_CAL=life_cal_bd6.json`), **nič nie je v hre, DB ani v pretekovom engine**; ceny neurčené. Tabuľky: `tabulky_v029.md`. Predchádzajúci podklad: `SIMULACIA_BICYKEL_V028_VYSLEDKY.md`.

## 1. Test 1 – koeficient zjazdu bŕzd 8 → 6

Najťažšia Rookie etapa je horská etapa Highlands Tour (175 km). Technické opotrebovanie bŕzd jedinou etapou (bez servisu v priebehu etapy):

| Koeficient | L1 očakávané | L2 očakávané | Pravdepodobnosť DNF na tejto etape L1 / L2 (šum etapy) |
|---|---|---|---|
| 8 (v0.2.8) | 91,2 % | 87,7 % | 18,7 % / 10,0 % |
| **6 (schválený test)** | **82,2 %** | **79,0 %** | **2,3 % / 0,6 %** |
| 4 (len informatívne) | 72,8 % | 70,0 % | 0 % / 0 % (aj pri najhoršom šume ×1,35) |

- Čerstvo servisované brzdy L1 aj L2 s dostatočnou životnosťou **zvládnu každú Rookie etapu pri očakávanom opotrebovaní** (rezerva 18–21 %). Zvyšné riziko je len extrémny chvost náhodnej premenlivosti etapy (šum etapy ±10 %, krajne ×1,35 – môj placeholder): v simulácii DNF z bŕzd **0,5 % Tour pri L1 a 0,1 % pri L2** (celé Rookie so všetkým vybavením L2: DNF 0,1 %).
- **Prísna záruka (aj pri najhoršom šume) by si vyžadovala koeficient ≈ 4.** Pri 6 ostáva malé riziko pre najzákladnejšie brzdy na jedinej etape, čo pokladám za prijateľné; rozhodnutie je tvoje.
- Kapacita bŕzd sa prekalibrovala (koeficient mení záťaž), pri L2 s +8 %, aby Rookie brzdy žili ≈ 2 Tour (inak 1,8).

## 2. Test 2 – vybavenie z nižšej ligy po postupe

Pridané: **ručná výmena kusu medzi etapami** (manažér ju robí sám; nič sa nenakupuje automaticky). Starostlivý manažér vymení kus, ak zostávajúca životnosť < 1,3 × **očakávaná** spotreba nasledujúcej etapy (profil etapy je známy, náhodný šum sa nepoužíva). Vybavenie sa nemusí kupovať pri postupe.

| Vybavenie po postupe | Bez výmeny medzi etapami | S výmenou medzi etapami | Výmen/sez. (primerané vybavenie ≈ 9–10) |
|---|---|---|---|
| Rookie L2 → Amateur/Continental | DNF 36,2 % | **DNF 0,1 %** | 14,9 (z toho 2,5 medzi etapami) |
| Rookie L1 → Amateur–Pro | 38,1 % | **0,8 %** | 17,1 (3,6) |
| L1 v Elite | 58,9 % | **0,8 %** | 20,0 (5,0) |
| Amateur L4 → Continental/Pro, Continental L6 → Pro | 0,2 % | 0,0 % | 9,9 / 9,5 |
| Pro L8 → Elite | 0,2 % | 0,0 % | 10,2 |

Dobre udržiavané vybavenie z predchádzajúcej ligy teda umožní dokončiť Tour pri 5–7 výmenách za sezónu navyše (L1 v Elite približne 11) a približne rovnakom počte servisov (15–17). Zvyšných 0,8 % pri L1 sú brzdy v chvoste šumu (test 1). Pre primerané vybavenie sa počty nezmenia (výmen +0,0–0,25 za sezónu), takže **význam vyšších úrovní ostáva** (životnosť aj opotrebovanie sa nemenili).

## 3. Test 3 – nastaviteľná hranica servisu + predikčná ochrana

Servis nastane, ak opotrebovanie ≥ hranica, **alebo** opotrebovanie + očakávané opotrebovanie nasledujúcej etapy × 1,3 ≥ 100 %. Predikcia používa výlučne deterministické očakávané opotrebovanie známej etapy (profil, km, úroveň, mechanik) – nie šum ani výsledok pretekov.

| Hranica | Rookie servisov | Amateur | Continental | Pro | Elite | DNF (všetky ligy) |
|---|---|---|---|---|---|---|
| len predikcia | 12,1 | 17,3 | 15,9 | 14,7 | 15,8 | ≤ 0,1 % |
| 80 % | 12,3 | 17,5 | 16,1 | 14,9 | 16,3 | ≤ 0,1 % |
| 70 % | 14,4 | 19,0 | 16,8 | 15,8 | 17,9 | ≤ 0,1 % |
| 60 % | 16,9 | 22,7 | 19,7 | 17,4 | 19,7 | ≤ 0,1 % |
| 50 % | 18,8 | 25,1 | 23,8 | 22,0 | 23,4 | ≤ 0,1 % |
| 40 % | 22,6 | 30,0 | 27,7 | 24,8 | 29,5 | ≤ 0,1 % |

Hranica servisy iba pridáva (vyššie čísla), predikcia drží DNF na nule pri každej hranici. Hráč má teda voľbu „menej servisov (len predikcia)“ až „opatrne (40–50 %)“ bez rizika DNF.

## 4. Mechanik pri finálnych bonusoch (20/20/35 % pri 100 %, lineárne; predikcia, výmena medzi etapami)

| Liga | Mechanik | Servisov | Výmen | Porúch | DNF |
|---|---|---|---|---|---|
| Amateur | bez / 50 % / 100 % | 17,3 / 16,0 / 14,7 | 9,9 / 8,9 / 7,9 | 1,68 / 1,38 / 1,10 | 0 |
| Continental | bez / 50 % / 100 % | 15,9 / 15,0 / 13,2 | 9,5 / 8,4 / 7,3 | 1,67 / 1,38 / 1,10 | 0 |
| Pro | bez / 50 % / 100 % | 14,7 / 13,6 / 11,2 | 9,1 / 8,1 / 6,8 | 1,67 / 1,38 / 1,12 | 0 |
| Elite | bez / 50 % / 100 % | 15,8 / 13,4 / 11,0 | 8,7 / 7,4 / 6,6 | 1,95 / 1,67 / 1,33 | 0 |

Životnosť pri strope ligy (Tour ligy; bez → 100 % mechanik): rám 6,3–7,9 → 8,4–9,8; kolesá 5,0–6,3 → 6,7–8,0; plášte 1,0–1,2 → 1,3–1,6; brzdy 2,1–2,4 → 2,7–3,2; pohon 3,0–4,0 → 4,1–5,1. Všetko v schválených rozsahoch, najodolnejší kus ≈ 9,8 Tour (≈ 2 sezóny).

## 5. Záverečná tabuľka parametrov

| Parameter | Hodnota |
|---|---|
| Bonus bicykla L10 oproti L1 | **3 %** (schválené) |
| Sezóna / etapy Tour | 5 Tour; Rookie 3, Amateur 4, Continental 4, Pro 4, Elite 5 etáp |
| Technické ciele (L1, Rookie, 3 etapy) | rám 30, kolesá 60, plášte 90, brzdy 90, pohon 60 % (ponechané) |
| Koeficient zjazdu bŕzd | **6** (zo 8); podiel zjazdu v horskej etape 8 % |
| Zníženie opotrebovania pri L10 | ×0,65 (lineárne od L1) |
| Mechanik (100 % skúseností) | −20 % technické, −20 % trvalé, −35 % poruchy; lineárne |
| Automatický servis | predikcia (×1,3 očakávané opotrebovanie nasledujúcej etapy) + nastaviteľná hranica jednotlivých komponentov |
| Výmena | vždy ručná (pred Tour aj medzi etapami); žiadny automatický nákup |
| Podlaha kapacity | každý kus zvládne najťažšiu Tour primeranej ligy +20 % |
| Zostup | zachová sa percentuálny technický stav aj percentuálna zostávajúca životnosť |

Kapacita životnosti (štandardné Tour; 1 = priemerná 3-etapová Rookie Tour; `life_cal_bd6.json`), spotreba = km × profil × komponent × (1 − trvalé zníženie mechanika):

| Úroveň | Rám | Kolesá | Plášte | Brzdy | Pohon |
|---|---|---|---|---|---|
| 1 | 6,03 | 4,98 | 1,49 | 2,18 | 3,05 |
| 2 | 7,29 | 5,94 | 1,52 | 2,81 | 3,75 |
| 3 | 8,56 | 6,90 | 2,06 | 3,43 | 4,45 |
| 4 | 9,82 | 7,86 | 2,10 | 4,06 | 5,16 |
| 5 | 10,10 | 8,07 | 2,15 | 4,18 | 5,34 |
| 6 | 10,38 | 8,28 | 2,19 | 4,30 | 5,52 |
| 7 | 10,67 | 8,56 | 2,23 | 4,41 | 5,65 |
| 8 | 10,96 | 8,84 | 2,28 | 4,52 | 5,78 |
| 9 | 12,02 | 9,75 | 2,43 | 5,01 | 6,44 |
| 10 | 13,09 | 10,65 | 2,67 | 5,51 | 7,09 |

Výsledky pri ligovom strope (bez mechanika): servisov 12,1 / 17,3 / 15,9 / 14,7 / 15,8 a výmen 10,6 / 9,9 / 9,5 / 9,1 / 8,7 za sezónu (Rookie → Elite); DNF ≤ 0,1 %. Oproti v0.2.8 je to približne rovnaké (servisov ±0,6, výmen ±0,1–0,3).

## 6. Predpoklady a otvorené veci

- Ručná výmena **medzi etapami** je nové pravidlo; v dokumentácii je zapísané ako schválené len v tomto zadaní (ak nie je žiaduce, vybavenie nižšej ligy bude po postupe nedokončiteľné – tabuľka v bode 2, stĺpec vľavo).
- Šum etapy ±10 % (krajne ×1,35), porucha 1 %/komponent/etapu a strata 60 s sú placeholder; všetky kapacity sú `BALANCE_PLACEHOLDER`.
- Týždne Tour pre rast skúseností mechanika sú odhad; 12-sezónny ustálený stav.
- Technické centrum nie je simulované (nasleduje v rámci technického zázemia).
