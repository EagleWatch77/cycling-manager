# Simulácia bicyklov, vybavenia, opotrebovania, servisu a mechanika – výsledky

Stav: 2026-12-16 · verzia podkladu 0.2.7 · **iba simulácia mimo hry** (žiadna zmena produkcie, DB, migrácií ani pretekového enginu).
Všetky čísla sú z `tabulky.md` (rovnaký priečinok), grafy `graf1`–`graf5`. Kód: `tools/sim-bicykel/`. Rozhodnutie o definitívnych hodnotách je na majiteľovi.

## 0. Čo je existujúce a čo je experimentálne

| Oblasť | Existuje v hre / kóde | Experimentálne pravidlo tejto simulácie |
|---|---|---|
| Pretekový engine | `RiderSnapshot.setup` („Equipment scalar ~1.00“) násobí výkon jazdca v etape. Engine sa v hre zatiaľ nevolá. Použitý **nezmenený** engine. | Mapovanie bicykel → `setup` (vzorec nižšie). |
| Komponenty | Tabuľky v `docs/bicykle-vybavenie/` (prehľad); technický stav a životnosť sú len dohoda (DECISIONS S11). | 5 komponentov × 10 úrovní, všetky parametre opotrebovania, životnosti a porúch. |
| Mechanik | V konfigurácii personálu je neutrálny 1,00. | Bonusy 0–30 % a rast skúseností zo simulácie trénera. |
| Technické centrum | Kód má kroky 0/5/10/15/20 % (riziko, zľava na opravy), nič ho nepoužíva. | **Nesimulované** (bonusy neschválené) – len poznámka v bode 6. |
| Ceny, platy | – | **Nenastavené.** Výstupom sú počty servisov a výmen za sezónu. |

**Mapovanie výkonu (experimentálne):** `setup = 1 + Bmax × Σ váha(komponent, profil) × (L−1)/9`. Bicykel L1 má `setup` presne 1. Váhy komponentov podľa profilu etapy (V1 podľa vlastností komponentov; V2 rovnaké; V3 rám+kolesá dominantné) dávajú takmer rovnaký súčet (±3 %). Skutočnosť „vplyv komponentov podľa profilu“ je teda **nastaviteľná, ale celkový efekt závisí hlavne od Bmax a krivky úrovní**.

## 1. Výkon na reálnom engine (150 polí × 40 jazdcov, polovica vybavená, rovnaké seedy)

Pole „úzke“ = OVR 69–75 (trhové okno), „široké“ = OVR 65–95. Profily: rovina 160 km, kopce 165, hory 170 (+zjazd), klasika 160.

| Max. bonus kompletný L10 vs L1 | Zisk vybavenej polovice (rovina) | Podiel víťazstiev vybavenej polovice (základ ~50 %) | Ekvivalent v OVR |
|---|---|---|---|
| 2 % | −138 s (−0,97 %) | 67–73 % | 1,2–1,7 |
| 3 % | cca −205 s (interpolácia medzi 2 % a 4,5 %, nemerané samostatne) | 73–82 % | 1,8–2,6 |
| 4,5 % | −279 s | 82–91 % | 2,6–3,9 |
| 6 % | −353 s | 89–97 % | 3,4–5,2 |

Ďalšie zistenia:
- **Rovnaká liga, rovnaké kvality jazdcov:** bicykel L10 vs L1 pri 4,5 % zdvihne šancu poraziť o 0–2 OVR lepšieho jazdca zo ~42 % na 58–66 %; pri 2 % na 50–53 %. Poraziť o 4+ OVR lepšieho: 17–26 % → 23–30 % (2 %) / 33–42 % (4,5 %) / 39–48 % (6 %).
- **Strop ligy:** Rookie (strop L2) dáva takmer nulu (4,5 %: −27…−33 s, 54–57 % víťazstiev) – v Rookie bicykel prakticky nerozhoduje. Úroveň sa naplno prejaví až od Continental (L6).
- **Krivka úrovní:** lineárna (L−1)/9 vs odmocnina: odmocnina dáva pri L4 ~1,7× lineárny efekt (rovina 219 s vs 375 s) – bicykel sa „nasýti“ skoro, strop liga už nič neprinesie. Odporúčam lineárnu.
- **Podiel komponentov (V1, 4,5 %):** rovina kolesá 30 %/plášte 25 %/pohon 25 %/rám 20 %/brzdy 0; kopce pohon 28 %/kolesá 27 %/rám 21 %/plášte 19 %/brzdy 4 %; klasika plášte 29 %/kolesá 24 %/pohon 21 %/rám 18 %/brzdy 8 %; hory kolesá 27 %/pohon 27 %/rám 23 %/plášte 18 %/brzdy 5 %.

**Odporúčanie:** maximálny bonus kompletného bicykla **3 %** (prijateľné okno 2–4,5 %). 3 % ≈ 2 OVR, bicykel teda nerozhoduje o všetkom. **6 % zamietnuť** (víťazstvo až 97 % pre lepšie vybavenú polovicu = bicykel prebíja jazdca). Pri 3 % je bicykel ≈ 2 OVR, takže jazdec o 3+ OVR lepší na slabšom bicykli má stále výhodu.

## 2. Opotrebovanie – overenie dĺžok Tour a kalibrácia

- Dĺžky podľa kódu (`LEAGUE_RACE_DAYS`, majiteľ 2026-11-17): Rookie 3, Amateur 4, Continental 4, Pro 4, Elite 5 etáp; `GAME_DESIGN.md` (r. 16) uvádza Continental a Pro po 5 → **zdokumentovaný rozpor, nerozhodnutý** (nevymýšľam; simulácia ide podľa kódu). V dátach je len 5 Tour (3× 5 etáp, 2× 3 etapy) – etapy v dátach pre vyššie ligy som preto len **mapoval** (nie schválené).
- Pôvodné ciele (Rookie, 3 etapy, bez servisu): plášte/brzdy ~90 %, kolesá/pohon ~60 %, rám ~30 %. Kalibrované ako **priemer cez 5 Tour** (tabuľka B0). Jednotlivé Tour sa líšia: Rookie Danube 33/66/98/92/65, Coastal 25/51/74/57/47, **Highlands 35/71/110/137/76** (rám/kolesá/plášte/brzdy/pohon).
- **Kľúčové zistenie:** ak je 90 % priemer, tak ťažšie alebo dlhšie Tour prekročia 100 % bez servisu: Amateur Highlands 48/97/151/**203**/106, Elite Danube 58/116/179/**221**/123. **Servis v priebehu Tour je preto nutný už od Amateur** a „servis len pred Tour“ je neudržateľný.
- Rám ~30 % na Tour pri 3 Tour/sezónu = ~90 % za sezónu → „servis rámu približne raz za sezónu“ **sedí** (tabuľka B5, hranica 70 %: 0,7–1,1 servisov rámu/sezónu).
- **Alternatívne ciele (B8):** ak by ciele boli ×0,7 (≈62/62/42/42) alebo ×0,5 (45/45/30/30), servis pred Tour stačí takmer vo všetkých ligách pri ×0,5 (DNF ≤ 0,5 %), pri ×0,7 ešte nie (DNF 15–29 % od Amateur). Na dohodnutých 90/60 % je nutný servis medzi etapami.
- **Zníženie opotrebovania na vyšších úrovniach (násobok pri L10: 1,0 / 0,8 / 0,65 / 0,5, lineárne podľa úrovne):** pri 0,65 a 0,5 klesne DNF servisu len pred Tour (Amateur 60→43 %), ale bez servisu medzi etapami stále nestačí. Odporúčam **0,65** (L10 opotrebuje o 35 % menej než L1; 0,5 je výrazný, ale zbytočne zjednodušuje servis).

## 3. Trvalá životnosť (v „štandardných Tour“, kapacita rastie lineárne s úrovňou)

Presety (rám, kolesá, plášte, brzdy, pohon; L10 má x× viac než L1): krátka {15, 9, 3, 3, 6} ×2, stredná {30, 18, 6, 6, 12} ×3, dlhá {60, 36, 12, 12, 24} ×4. Detail tabuľka B3 (etapy/Tour/sezóny pred výmenou, všetky ligy a úrovne).

Príklad Rookie, stredná: plášte L1 = 5,3 Tour (1,8 sezóny), L10 = 17,3 Tour (5,8 sezóny); rám L1 = 9,7 sezóny. Elite: plášte L1 1,2 sezóny, L10 3,9 sezóny; rám L10 20,7 sezóny.
- **Krátka:** plášte/brzdy sa menia 1–2× za sezónu (3–5 výmen spolu na sezónu na L1) – príliš záťažové.
- **Stredná:** 0,3–0,8 výmeny za sezónu pri strope ligy, 1,2–2,1 pri L1 (tabuľka B4) – obmedzuje zadržiavanie starého kusu, ale nesúži.
- **Dlhá:** takmer nikdy sa nemení (Continental+ pri strope 0 výmen/sezónu) → životnosť by bola bez významu.
- **Kombinácie úrovní (B3c):** najslabší komponent určuje frekvenciu výmen (L10 rám + L1 zvyšok: 2,4 výmeny/sezónu v Elite); nevyvážený bicykel je dražší na údržbu, čo je žiaduci tlak.
**Odporúčanie: stredná životnosť.**

## 4. Servis a DNF (rozhodnutie „DNF z celej Tour pri 100 % opotrebovaní/vyčerpanej životnosti počas etapy“)

Bicykel na strope ligy, stredná životnosť, opotrebovanie 0,65 (B1). Podiel Tour s DNF:

| Politika | Rookie | Amateur | Continental | Pro | Elite |
|---|---|---|---|---|---|
| bez servisu | ~96 % | ~97 % | ~97 % | ~97 % | ~96 % |
| servis len pred Tour | 23,9 % | 50,1 % | 41,2 % | 40,1 % | 42,8 % |
| servis po každej etape | ~0 % (43–62 servisov komponentov/sezónu) | | | | |
| **auto 40 %** | 1,0 % | 0,4 % | 0,2 % | 0,0 % | 0,0 % |
| auto 50 % | 1,3 % | 2,2 % | 3,2 % | 4,1 % | 0,5 % |
| auto 60 % | 6,4 % | 16,7 % | 17,6 % | 9,9 % | 4,2 % |
| auto 70 % | 23,9 % | 36,2 % | 29,7 % | 20,7 % | 14,4 % |

Servisov komponentov za sezónu pri auto 40 %: Rookie 16,4, Amateur 20,0, Continental 18,8, Pro 17,5, Elite 19,0; pri 50 %: 13,7 / 16,8 / 16,1 / 14,9 / 15,4; pri 60 %: 12,1 / 14,4 / 13,0 / 12,0 / 12,9. Výmen za sezónu pri strope (auto 60 %, stredná životnosť): Rookie 0,83, Amateur 0,83, Continental 0,39, Pro 0,33, Elite 0,33. Technických porúch (placeholder základ 1 % na komponent/etapu, strata 60 s): 0,5–1,0 za sezónu; citlivosť na základ B7 (0,5 %: 0,4; 2 %: 1,4–2,0).
Opotrebovanie **počas** etapy sa kontroluje po každom 5-km úseku: DNF nastane aj keď komponent „dôjde“ uprostred etapy – preto stačí 40–50 % hranica, nie 80 %.

**Odporúčané nastavenia automatického servisu (hranica technického opotrebovania):** Rookie 50 %, Amateur–Elite 40 %. Rám: hranica 70 % → ~1 servis/sezónu. Servis „pred Tour len“ nie je odporúčaný; manuálny servis medzi etapami zostáva vždy k dispozícii.

## 5. Mechanik (od Amateur; bonusy pri 100 % skúseností, lineárne podľa skúseností; reálny rast zo simulácie trénera, priemer ~70 %)

Tabuľka B6d (auto 40 %), rozdiely voči bez mechanika:

| | Servisov/sez. | Výmen/sez. | Porúch/sez. | DNF |
|---|---|---|---|---|
| M2 (20/20/35) reálny rast | −9…−12 % | Amateur −16 %, Continental −29 %, Pro/Elite ~0 | −26 % | ~0 |
| M2 pri 100 % skúseností | −13…−19 % | Amateur −41 % | −36…−37 % | 0 |
| M3 (30/30/50) reálny rast | −15…−20 % | Amateur −43 % | −36…−37 % | ~0 |
| M3 pri 100 % | −21…−28 % | Amateur −58 %, Elite −18 % | −51…−52 % | 0 |

- Mechanik je **komfort/úspora, nie podmienka**: pri správnom nastavení auto servisu (40 %) je DNF aj bez neho takmer nulové. Rozhoduje, keď je auto servis nastavený príliš voľne (60 %: Amateur DNF 16,7 % → M2 12,6 %, M3 7,9 % pri reálnom raste; 2,2 % pri 100 %).
- **Zložky osobitne:** technické −30 % znižuje servisy o 17–27 % a DNF; trvalé −30 % znižuje výmeny (Amateur −51 % až −60 %, Elite −23 % pri 100 %); poruchy −50 % znižujú poruchy o 35–50 %, ale nemenia servisy ani DNF (strata času ~60 s za poruchu).
- **Rast skúseností:** pri 50 % skúseností má mechanik vyše polovice užitku (B6b: Pro 0→50 %: DNF 9,9→2,1 %). Vstup už od 3.–5. sezóny klubu (B6c) vedie k priemeru skúseností 92–100 %.
- **Odporúčanie maximálnych bonusov pri 100 % skúseností: technické 20 %, trvalé 20 %, poruchy 35 %** (M2). M3 (30/30/50) je už „takmer zbytočne silný“ (znižuje servisy o ďalšie ~8 b. b., výmeny o ďalších 17–43 %). Konzistentné s trénerom (20 %).
- **Technické centrum** je nesimulované; ak bude schválené, jeho bonusy (kód: 0–20 % riziko/oprava) by sa s mechanikom skladali – odporúčam ich schváliť až po tomto rozhodnutí a zobrať ako samostatnú simuláciu.

## 6. Zostup do nižšej ligy (zmena pravidla)

Nové pravidlo: komponenty nad stropom sa automaticky znížia na povolenú úroveň, **zachovajú technický stav a zostávajúcu životnosť**, bez kompenzácie, pôvodná úroveň sa pri postupe neobnoví. **Nejasnosť (otvorená otázka):** zostávajúca životnosť je (A) absolútna (Tour), ale najviac nová kapacita nižšej úrovne, alebo (B) pomerná (podiel zostávajúcej kapacity)? Príklad stredná životnosť, plášte L8→L4, 50 % spotrebované: A) 7,7 Tour (77 % novej kapacity), B) 5,0 Tour (50 %). B je prísnejšie a jednoduchšie vysvetliteľné; A je výhodné pre hráča (jeho kus sa „zregeneruje“ do vyššej pomernej životnosti). Odporúčanie: **B** (pomer), kým majiteľ nerozhodne inak. Tabuľka B9.

## 7. Podklad pre ekonomickú simuláciu (bez cien)

Za sezónu (3 Tour) a bicykel na strope ligy, auto servis 40 % / 50 %, stredná životnosť, bez mechanika:
- Servisov komponentov: 16–20 / 14–17.
- Výmen komponentov (tabuľka B4, auto 60 %; pri 40 % o niečo viac, napr. Amateur 0,85, Continental 0,48): Rookie 0,83; Amateur 0,83; Continental 0,39; Pro 0,33; Elite 0,33.
- Porúch: 0,5–1,0 (strata času ~60 s, placeholder).
- Pri L1 bicykli (nový manažér): 1,2–2,1 výmeny za sezónu, najmä plášte a brzdy.

## 8. Predpoklady a spoľahlivosť

- 150 polí × 40 jazdcov × 12 konfigurácií výkonu; 490 konfigurácií opotrebovania, 3000 manažérov × 6 sezón (životnosť 1000 × 24 sezón). Rovnaké náhodné vstupy (hash seedy) pre všetky varianty.
- 3 Tour/sezónu (`maxSeasonTours`, placeholder), mechanik od klubovej sezóny nájmu, Rookie bez mechanika; všetky životnostné, poruchové a časové hodnoty sú **BALANCE_PLACEHOLDER** – nie finálne.
- Opotrebovanie je simulované modelom po 5-km úsekoch (rozdelenie terénu, záťaž podľa komponentu, šum ±10 %); nie reálne trasy – v hre nie sú dáta etáp pre všetky ligy.
- Nezahrnuté: ceny, Technické centrum, offline manažéri (auto servis je vždy zapnutý v modeli), reálne rozloženie hráčov v ligách.

## 9. Otvorené otázky pre majiteľa

1. Počet etáp Continental/Pro: kód 4, `GAME_DESIGN.md` 5.
2. Zostup – absolútna (A) alebo pomerná (B) zostávajúca životnosť.
3. Maximálny bonus bicykla (odporúčam 3 %, okno 2–4,5 %).
4. Bonusy mechanika (odporúčam 20/20/35) a či má mať Technické centrum vlastné.
5. Cieľové opotrebovanie 90/90/60/60 % vs ľahšie (×0,7) – dohodnuté čísla vyžadujú servis medzi etapami.
6. Presety životnosti (odporúčam strednú) a hranica auto servisu (Rookie 50 %, ostatné 40 %).

## 10. Reprodukcia

`tools/sim-bicykel/`: `perf.ts` (výkon), `wear.ts` (opotrebovanie), `jobs.py`/`jobs_extra.py` (konfigurácie), `calib.ts`, `analyze.py` (tabuľky a grafy). Výpočty stoja 2 CPU jadrá cca 30–60 min. Hodnoty sa nenapájajú na hru.
