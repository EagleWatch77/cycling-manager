# Simulácia v0.2.8 – životnosť, servis, výmeny, DNF a mechanik (podklad pre finálne parametre)

Stav: 2026-12-16 · iba izolovaná simulácia (`tools/sim-bicykel/wear2.ts`), **nič nie je v hre, DB ani v pretekovom engine**. Ceny nie sú určené. Výkonnostná simulácia sa neopakovala; bonus bicykla 3 % ostáva kandidát na finálne potvrdenie. Všetky tabuľky: `tabulky_v028.md`, grafy `graf6`–`graf8`.

## 1. Čo je nové oproti v0.2.7

| Oblasť | Zmena v simulácii (z vašich schválených pravidiel) |
|---|---|
| Sezóna | 5 Tour (predtým 3). V každej sezóne sa jazdí všetkých 5 Tour z dát v náhodnom poradí. |
| Brzdy | Zjazdy zaťažujú brzdy výraznejšie: koeficient zjazdu 5 → 8, podiel zjazdu v horskej etape 5 → 8 % (experimentálne čísla). Cieľové technické opotrebovanie (plášte/brzdy ~90, kolesá/pohon ~60, rám ~30 % na 3-etapovej Rookie Tour) sa **nemenilo**, kalibrácia je prepočítaná. |
| Životnosť | Nie je „počet Tour“. Kus spotrebúva životnosť **podľa záťaže** (km × profil etapy × komponent); kapacita závisí od komponentu a úrovne; mechanik znižuje spotrebu (trvalé zníženie). Počet Tour je len výsledok. |
| Plášte | Kapacita musí zvládnuť najťažšiu Tour s rezervou (každý kus musí unesť najnáročnejšiu Tour primeranej ligy +20 %). |
| Výmena | Žiadna automatická výmena. Starostlivý manažér vymení kus pred Tour, ak zostávajúca životnosť < 1,1 × očakávaná spotreba nasledujúcej Tour. |
| Servis | Nová politika `predict`: pred etapou sa obnoví komponent, ktorý by pri očakávanom opotrebovaní nasledujúcej etapy ×1,3 prekročil 100 %. Porovnané s prahmi 30–70 %. |
| Zostup | Percentuálny technický stav aj percentuálna zostávajúca životnosť sa zachovajú (tabuľka T5). |
| Mechanik | Kandidátske bonusy 20/20/35 % pri 100 % skúseností (lineárne). Simulované bez, pri 50 %, 100 % a pri reálnom raste skúseností (zo simulácie trénera). |

## 2. Tabuľka životnosti – 5 komponentov × úrovne 1–10 (T1)

**Odporúčaná kapacita** v „štandardných Tour“ (1 = záťaž priemernej 3-etapovej Rookie Tour; Tour ligy Amateur–Pro ≈ 1,3×, Elite ≈ 1,45–1,8× podľa komponentu, tabuľka T0):

| Úroveň | Rám | Kolesá | Plášte | Brzdy | Pohon |
|---|---|---|---|---|---|
| 1 | 6,03 | 4,98 | 1,49 | 2,06 | 3,05 |
| 2 | 7,29 | 5,94 | 1,52 | 2,64 | 3,75 |
| 3 | 8,55 | 6,90 | 2,06 | 3,38 | 4,45 |
| 4 | 9,81 | 7,86 | 2,10 | 4,12 | 5,15 |
| 5 | 10,09 | 8,07 | 2,15 | 4,26 | 5,34 |
| 6 | 10,38 | 8,28 | 2,19 | 4,39 | 5,52 |
| 7 | 10,67 | 8,56 | 2,23 | 4,54 | 5,65 |
| 8 | 10,96 | 8,84 | 2,28 | 4,68 | 5,78 |
| 9 | 12,02 | 9,75 | 2,43 | 5,22 | 6,44 |
| 10 | 13,09 | 10,65 | 2,67 | 5,75 | 7,09 |

Pri úrovniach 1–4 pre plášte a 1–2 pre brzdy sa uplatnila **podlaha** (kus musí zvládnuť najťažšiu Tour primeranej ligy +20 %), inak by čerstvé plášte L1 nedokončili Highlands Tour.

**Skutočný priemerný vek kusu pri ligovom strope** (Tour danej ligy; bez mechanika → s mechanikom 50 % → 100 %), `predict`, starostlivý manažér (T1, T1b):

| Komponent | Cieľ | Rookie (L2) | Amateur (L4) | Continental (L6) | Pro (L8) | Elite (L10) |
|---|---|---|---|---|---|---|
| Rám | 6–10 | 6,3 | 6,7 → 7,5 → 8,4 | 7,1 → 7,9 → 8,9 | 7,5 → 8,4 → 9,4 | 7,9 → 8,8 → **9,8** |
| Kolesá | 5–8 | 5,0 | 5,3 → 5,9 → 6,7 | 5,7 → 6,3 → 7,1 | 6,0 → 6,7 → 7,6 | 6,3 → 7,1 → **8,0** |
| Plášte | ≈ 1 | 1,0 | 1,1 → 1,2 → 1,3 | 1,1 → 1,2 → 1,5 | 1,2 → 1,3 → 1,6 | 1,2 → 1,4 → 1,6 |
| Brzdy | 2–3 | 1,9 | 2,1 → 2,2 → 2,7 | 2,2 → 2,5 → 2,8 | 2,3 → 2,7 → 3,1 | 2,4 → 2,8 → 3,2 |
| Pohon | 3–5 | 3,0 | 3,2 → 3,7 → 4,1 | 3,5 → 3,9 → 4,6 | 3,7 → 4,1 → 4,7 | 4,0 → 4,6 → 5,1 |

Najodolnejší kus (rám L10, Elite, mechanik 100 %) vychádza **9,8 Tour ≈ 2 sezóny**, v súlade s limitom 10 Tour. Rookie nemá mechanika; brzdy v Rookie (1,9 Tour) sú tesne pod dolnou hranicou cieľa (2–3), čo je dôsledok toho, že Highlands zjazdy brzdy zaťažujú najviac; riešenie nižšie (bod 7). Životnosť po úrovniach pre každú ligu (rozdiel s úrovňou) je v T1; rám L10 v Elite vydrží priemerne ≈ 5 600 km (T1b).

## 3. Servisy a výmeny podľa ligy (T2; ligový strop, bez mechanika, `predict`, 5 Tour)

| Liga | Servisov spolu | Návštev servisu | Rám | Kolesá | Plášte | Brzdy | Pohon | Výmen spolu | Porúch |
|---|---|---|---|---|---|---|---|---|---|
| Rookie | 11,7 | 7,7 | 0,74 / 1,2 | 0,95 / 2,9 | 4,97 / 1,7 | 2,63 / 3,3 | 1,61 / 2,5 | 10,9 | 1,4 |
| Amateur | 17,1 | 10,2 | 0,69 / 1,4 | 0,89 / 3,3 | 4,49 / 3,5 | 2,32 / 5,8 | 1,48 / 3,1 | 9,9 | 1,7 |
| Continental | 15,9 | 9,8 | 0,65 / 1,3 | 0,83 / 3,1 | 4,44 / 3,0 | 2,22 / 5,7 | 1,38 / 2,7 | 9,5 | 1,7 |
| Pro | 14,6 | 9,0 | 0,61 / 1,2 | 0,78 / 2,6 | 4,22 / 2,8 | 2,12 / 5,6 | 1,28 / 2,5 | 9,0 | 1,7 |
| Elite | 15,8 | 10,3 | 0,58 / 1,1 | 0,74 / 2,8 | 4,16 / 3,1 | 2,03 / 6,3 | 1,20 / 2,4 | 8,7 | 2,0 |

(Bunky komponentov: výmen / servisov za sezónu.) Servisov spolu je 12–17 za sezónu, teda v schválenom pásme 14–20 (Rookie je pod ním, lebo má kratšie Tour). Plášte sa menia takmer po každej Tour (4,2–5,0 výmen za 5 Tour), brzdy 2,0–2,6×, pohon 1,2–1,6×, kolesá 0,7–0,95×, rám 0,6–0,7× za sezónu.

Nový manažér so starým oceľovým bicyklom (všetko nové L1, Rookie): 10,9 servisov, 12,2 výmeny za sezónu (plášte 4,9, brzdy 3,2), **DNF 3,9 %** (T2b, T2c).

## 4. Mechanik 20/20/35 %: bez mechanika vs 50 % vs 100 % skúseností (T3, `predict`)

| Liga | Mechanik | Servisov/sez. | Výmen/sez. | Porúch/sez. | DNF |
|---|---|---|---|---|---|
| Amateur | bez | 17,1 | 9,88 | 1,68 | 0,6 % |
| | 50 % | 16,0 (−6 %) | 8,94 (−9 %) | 1,38 (−18 %) | 0,3 % |
| | 100 % | 14,6 (−14 %) | 7,85 (−21 %) | 1,10 (−34 %) | 0,3 % |
| Continental | bez / 50 % / 100 % | 15,9 / 15,0 / 13,4 | 9,52 / 8,45 / 7,26 | 1,66 / 1,38 / 1,10 | 0,1 / 0,2 / 0,3 % |
| Pro | bez / 50 % / 100 % | 14,6 / 13,8 / 11,7 | 9,02 / 8,07 / 6,76 | 1,67 / 1,38 / 1,11 | 0,3 / 0,2 / 0,2 % |
| Elite | bez / 50 % / 100 % | 15,8 / 14,0 / 11,6 | 8,71 / 7,38 / 6,54 | 1,95 / 1,68 / 1,33 | 0,2 / 0,2 / 0,1 % |

Pri reálnom raste skúseností (ø 85 % pri najatí od 1. sezóny – optimistické) sú úspory −12…−22 % servisov, −17…−22 % výmen, −27…−30 % porúch. **Mechanik šetrí servisy, výmeny a poruchy, ale pri politike `predict` DNF nerozhoduje** (je ~0 aj bez neho). Rozhoduje, ak je automatický servis nastavený po prahu 40 % (Amateur: DNF 8,5 % → 2,2 % pri 50 % skúseností), t. j. mechanik robí hráčovo nastavenie odpustnejším. Technické centrum sa nesimulovalo.

## 5. Pravdepodobnosť DNF – opotrebovanie vs vyčerpanie životnosti (T4)

Ligový strop, bez mechanika, podiel Tour:

| Liga | Servis len pred Tour | Prah 40 % (opotr. / život.) | Prah 60 % | **`predict` ×1,3** (opotr. / život.) | Servis po každej etape |
|---|---|---|---|---|---|
| Rookie | 23,5 % (23,3 / 0,2) | 2,2 % | 10,1 % | **2,2 % (2,0 / 0,3)** | 2,2 % |
| Amateur | 49,5 % | 8,5 % | 19,5 % | **0,6 % (0,4 / 0,2)** | 0,7 % |
| Continental | 41,1 % | 2,6 % | 21,0 % | **0,1 % (0,0 / 0,1)** | 0,1 % |
| Pro | 40,3 % | 0,9 % | 24,9 % | **0,3 % (0,0 / 0,3)** | 0,3 % |
| Elite | 42,4 % | 2,0 % | 27,3 % | **0,2 % (0,0 / 0,2)** | 0,2 % |

- **Technické opotrebovanie:** servis len pred Tour nestačí (40–50 % DNF). Prah 40 % má 23–29 servisov za sezónu (nad pásmom 14–20), prahy pre pásmo 14–20 (60–70 %) dávajú 10–37 % DNF. **Pásmo 14–20 servisov s DNF < 1 % dosiahne len `predict`.**
- **Rookie:** zvyšné ≈ 2 % DNF sú takmer výlučne brzdy L1–L2 na horskej etape Highlands (etapa spotrebuje ≈ 90 % bŕzd L1, šum ±10 % ju môže posunúť nad 100 %). Pri L1 3,6 %, pri L2 2,0 %, pri L4+ 0,4 %.
- **Vyčerpanie životnosti** pri starostlivom manažérovi (rezerva 1,1) 0,1–0,3 %. Bez rezervy (1,0) 3,2–5,9 %, pri nedbalom manažérovi (výmena až pri nedostatku) **52–65 %** (T4b) – vyčerpanie životnosti uprostred etapy je preto tvrdá chyba hráča, nie náhoda.
- **Poddimenzované vybavenie** (T2c): Amateur s L1–2 má DNF 36–38 % (plášte nezvládnu ťažšie Tour), L3 1,8 %, L4 0,6 %; Elite s L3 8,7 %, L4 4,9 %, L6 1,1 %, L8 0,3 %.
- **Zníženie opotrebovania pri L10** (T4c, násobok 1,0/0,8/0,65/0,5): pri 1,0 je DNF 8 % a 20–25 servisov; 0,65 → 15,8 servisov Elite; 0,5 → 8,8 (príliš málo servisov, úroveň by robila servis zbytočným). Odporúčané **0,65**.

## 6. Zostup (T5)

Pri zostupe sa komponent prevedie na úroveň stropu nižšej ligy a **zachová sa percento technického stavu aj percento zostávajúcej životnosti**. Príklad rám Pro L8 → Amateur L4, 50 % spotrebované: zostáva 50 % (5,48 → 4,90 štandardných Tour). Absolútna zostávajúca životnosť sa pritom mierne zmení podľa kapacity novej úrovne (tabuľka T5), no percento ostáva rovnaké, takže zostup nie je ani trestom, ani „resetom“.

## 7. Odporúčané finálne parametre (kandidáti na schválenie)

| Parameter | Odporúčanie | Podklad |
|---|---|---|
| Sezóna | 5 Tour | schválené |
| Technické ciele (L1, Rookie, 3 etapy, priemer 5 Tour) | rám 30, kolesá 60, plášte 90, brzdy 90, pohon 60 % – ponechané | schválené |
| Zníženie opotrebovania pri L10 | ×0,65 (lineárne od L1) | T4c |
| Kapacita životnosti | tabuľka v bode 2 (štand. Tour), spotreba = km × profil × komponent × (1 − trvalé zníženie mechanika) | T1 |
| Plášte | kapacita ≥ 1,2 × najťažšia Tour primeranej ligy; manažér vymieňa spravidla po každej Tour | T1, T2 |
| Automatický servis | politika „predikcia“: servis pred etapou, ak opotrebovanie + očakávané opotrebovanie etapy × 1,3 ≥ 100 %; používateľ môže nastaviť aj vlastný prah | T4 |
| Výmena | vždy ručná; hra má pred Tour upozorniť, ak zostávajúca životnosť < 1,1 × očakávaná spotreba Tour (a farbou zobraziť rezervu) | T4b |
| Mechanik | 20 % technické, 20 % trvalé, 35 % poruchy pri 100 % skúseností, lineárne | T3 |
| Bonus bicykla | 3 % ponechané na potvrdenie (výkon sa neopakoval) | v0.2.7 |

Počty servisov a výmen pre ekonomiku sú v T2/T3/T3b; ceny nie sú určené.

## 8. Predpoklady, obmedzenia a otvorené otázky

1. **Rozpor 14–20 servisov vs prah:** servis podľa jednoduchého prahu opotrebovania má pri 5 Tour 23–29 servisov (prah 40 %) alebo > 10 % DNF (prahy 60–70 %). Pásmo 14–20 s DNF < 1 % dáva iba predikčný servis. Potrebné schváliť, či má hra „inteligentný“ automatický servis.
2. **Poddimenzované vybavenie** po postupe (L1–L2 v Amateur ≈ 36–38 % DNF). Buď je to zámer (nutnosť kúpy pri postupe), alebo treba zmäkčiť podlahu životnosti pre plášte/brzdy.
3. **Brzdy v Rookie:** horský Highlands s L1–L2 bŕzdami má 2–4 % DNF cez Tour; koeficient zjazdu 8 a podiel 8 % sú experimentálne. Alternatíva: koeficient 6.
4. **Dĺžky Tour:** simulácia ide podľa kódu (Rookie 3, Amateur–Pro 4, Elite 5 etáp; dve Tour majú v dátach len 3 etapy). `GAME_DESIGN.md` uvádza pre Continental a Pro 5 – nerozhodnuté.
5. **Kalendár:** týždne Tour pre rast skúseností mechanika (2, 4, 6, 8, 10) sú pracovný odhad; mechanik najatý od 1. klubovej sezóny je optimistický.
6. Poruchy (základ 1 %, strata 60 s) a šum etáp ±10 % sú placeholder. Technické centrum nie je simulované.
7. Všetky kapacity sú `BALANCE_PLACEHOLDER` až do schválenia.

## 9. Reprodukcia

`cd apps/web && tsx --tsconfig tsconfig.json ../../tools/sim-bicykel/wear2.ts <jobs.jsonl> <out.jsonl>`; konfigurácie `jobs2.py` (157 konfigurácií × 2 000 manažérov × 12 sezón, rovnaké náhodné vstupy), kalibrácia kapacity `calib2.ts` (výstup `life_cal.json`), spracovanie `analyze2.py`.
