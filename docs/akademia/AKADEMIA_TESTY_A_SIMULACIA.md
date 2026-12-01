# Akadémia – testy a simulácia

Všetko lokálne (Postgres 16, Node 22). Nič z produkcie.

| Kontrola | Výsledok |
|---|---|
| `npm run typecheck` (engine + web) | bez chýb |
| `npm -w @cycling/web run i18n:check` | OK, 7 jazykov, 1012 kľúčov |
| TS testy (`node scripts/run-tests.mjs`, všetky `*.test.ts(x)`) | 74 OK, 1 nie OK: `sponsors/catalog.test.ts` (padá aj bez mojich zmien); akadémia: `AcademyView` 39 kontrol, `config` 56 kontrol |
| `npm run web:build` | prešiel (so zmockovaným Google Fonts, pozri report) |
| SQL `facility_scale_15.test.sh` | 85 PASS, 0 FAIL |
| SQL `academy_foundation.test.sh` | 102 PASS, 0 FAIL |
| SQL `academy_training.test.sh` | 42 PASS, 0 FAIL (vrátane fail-closed a opakovaného spustenia migrácie 01) |
| SQL `academy_races.test.sh` | 62 PASS, 0 FAIL |
| SQL `academy_departure.test.sh` | 49 PASS, 0 FAIL |
| `run-tests.selftest.mjs` | OK, 9 prípadov |

## Čo SQL testy dokazujú
- **Zázemie:** rovnakí jazdci trénovaní pred migráciou (staré úrovne) a po nej (×3) majú **identické** výsledky, obe tréningové cesty, všetky veky.
- **Súkromie:** klient nevie čítať skryté tabuľky, volať generátor ani náhodnú funkciu, vkladať/meniť juniorov; JSON ponuky nemá skryté polia; prehľad nikdy neobsahuje potenciál, trénovateľnosť, aptitúdy ani tvar.
- **Ponuky:** jedna na manažéra a týždeň, opakované volanie vráti tú istú, platí do nedele 00:00 Bratislava, 8 súbežných volaní = 1 ponuka, expirované sa nedajú prijať, odmietnutá sa nevráti.
- **Kapacita:** 4. junior zamietnutý, uvoľnenie miesta funguje, 5 súbežných prijatí pri 3 miestach = presne 3.
- **Odhaľovanie:** presne 69 d 23 h → nič, 70 d → 7 atribútov, 140 d → 19, 210 d → odhad vývoja; odhalené hodnoty sú pravdivé.
- **Tréning:** každý dokončený týždeň raz, idempotentne; bonus úrovne 7 = +12 %, úrovne 15 = +20 %; tréner 1,20 / 0,85 = +20 % / −15 %; Training/Recovery/Team Center nič nemenia; 6 súbežných doťahovaní = jedno.
- **Bez spätných bonusov:** zameškané týždne sa pri vylepšení zázemia, zostupe aj postupe ligy dotrénujú s PÔVODNOU úrovňou.
- **Parita s TypeScriptom:** 300 vygenerovaných juniorov × 20 herných týždňov (2 sezóny) cez SQL funkciu aj cez TS jadro Development V2 → **0 rozdielov** vo všetkých 13 trénovaných atribútoch.
- **Distribúcie generátora (6000 kandidátov, seedovaný zdroj len v testovacej DB):** všetci v OVR okne svojho veku; podiely vekov a hviezd v tolerancii (1★ 35,5 %, 2★ 44,9 %, 3★ 13,8 %, 4★ 4,5 %, 5★ 1,3 %); všetkých 16 krajín a 7 tvarov; atribúty 1–200; aptitúdy v [−1, 1].
- **Parita konfigurácie:** `lib/academy/config.ts` = riadky `academy_config` (45 kontrol).

## Simulácia
Zhoda s simuláciou č. 2: 1000 U19 juniorov celý pobyt na úrovni 6, tréner 1,00 – medián koncového OVR **62** (začiatok 49, priemerný nárast 11,9) oproti 63 v simulácii č. 2. Rozdiel ~1 OVR pochádza z iného rozdelenia týždňa príchodu a iných náhodných čísel. Presné zopakovanie (10 000 jazdcov, rovnaké semená, Tour 2/4/6/8/10) sa urobí v etape 8, keď budú juniorské preteky.

## Etapa 5 – čo dokazuje `academy_races.test.sh` (62 kontrol)
- Snímka pri registrácii: záznamy vznikajú pri vložení registrácie; junior prijatý po registrácii počká na ďalšiu Tour; neskorá registrácia (po začiatku týždňa Tour) záznam nevytvorí; registrácia z minulej sezóny pred príchodom nie.
- Registrácia hlavného jazdca prejde aj keď snímka zlyhá (iba varovanie).
- Nástupca aj bežný junior pretekajú v rámci vekového limitu a po jeho prekročení nie; nástupca trénuje o rok dlhšie.
- Výsledky: 5 skóre etáp, profil etáp z Tour (rovinatá, kopcovitá, horská…), víťaz s lepšími atribútmi je prvý v každej etape aj celkovo, JSON obsahuje len miesta (žiadne skóre ani atribúty), opakované čítanie (aj inými manažérmi) nemení nič, uložené skóre sa nemenia, náhodnosť je pevná pre (záznam, etapa) a v ⟨−1; 1⟩, pri vypnutej náhodnosti sa skóre rovná BaseSegmentSkill enginu pre všetky 4 profily.
- Ohraničené dokončovanie: 13 čakajúcich záznamov, `finalize_batch` 5 → po 1. čítaní 7 čaká a poradie sa ešte nezobrazí, po 3. je konečné s 13 účastníkmi a každé miesto 1–13 sa vyskytuje práve raz; manažér mimo skupiny s dlžným tréningom sa nespracoval nikdy.
- Zrušenie registrácie (budúca Tour = záznam sa zruší, minulá Tour = výsledok ostane), prepustený junior už nezačne, kaskádové mazanie jazdca nič neblokuje, poistka zruší nespracovateľný záznam.
- Experience +2, strop 200, nič nevytvára dnf/dns, 6 súbežných volaní = 1 záznam + 5 skóre etáp + +2 raz, opakované spustenie migrácií 03 a 04, rollback migrácie 04 a opätovné nasadenie.

## Etapa 6 – čo dokazuje `academy_departure.test.sh` (49 kontrol)
- U19 pri 20 a U23 pri 24 odchádzajú na začiatku sezóny prechodu (`left_at`), dotrénované presne týždne pred prechodom; mladší junior ostáva.
- Odídený junior sa nemaže (záznam aj skryté dáta ostávajú), nezaberá miesto (obsadenosť 1/3), netrénuje, nedá sa znova prepustiť, JSON nemá cenu, poplatok ani skryté hodnoty; hlavný jazdec sa nemení.
- Nástupca: jeden naraz (unikátny index), zmena nahradí predchádzajúceho, opakovanie je neškodné, zrušenie, cudzí/neznámy junior je odmietnutý, klient nemôže zapisovať príznak ani volať interné funkcie, pri vypnutom vypínači odmietnuté.
- Nadlimitný nástupca (vek 20 pri U19) ostáva a trénuje, nepreteká; zrušenie alebo nahradenie ho okamžite odošle; nástupca s vekom limit+1 odíde na začiatku sezóny (neskoré dopočítanie).
- Odchod zruší čakajúce štarty; manažér v Rookie vidí a spravuje svojich juniorov.
- Opakované spustenie migrácií, rollback nemaže odídených juniorov, tréning funguje, opätovné nasadenie.
