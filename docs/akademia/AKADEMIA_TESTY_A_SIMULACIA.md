# Akadémia – testy a simulácia

Všetko lokálne (Postgres 16, Node 22). Nič z produkcie.

| Kontrola | Výsledok |
|---|---|
| `npm run typecheck` (engine + web) | bez chýb |
| `npm -w @cycling/web run i18n:check` | OK, 7 jazykov, 988 kľúčov |
| TS testy (`node scripts/run-tests.mjs`, všetky `*.test.ts(x)`) | 74 OK, 1 nie OK: `sponsors/catalog.test.ts` (padá aj bez mojich zmien); akadémia: `AcademyView` 29 kontrol, `config` 48 kontrol |
| `npm run web:build` | prešiel (so zmockovaným Google Fonts, pozri report) |
| SQL `facility_scale_15.test.sh` | 85 PASS, 0 FAIL |
| SQL `academy_foundation.test.sh` | 102 PASS, 0 FAIL |
| SQL `academy_training.test.sh` | 42 PASS, 0 FAIL (vrátane fail-closed a opakovaného spustenia migrácie 01) |
| SQL `academy_races.test.sh` | 41 PASS, 0 FAIL |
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

## Etapa 5 – čo dokazuje `academy_races.test.sh`
- Štart len pri prihláške hlavného jazdca pred týždňom Tour; bez prihlášky, s neskorou prihláškou, so staršou sezónou pred príchodom, alebo pri príchode po Tour = žiadny štart (žiadni počítační jazdci).
- +2 skúsenosti a prepočet OVR + história `tour`; idempotencia; strop 200; 6 súbežných volaní = 1 štart.
- Nástupca a junior nad limitom kategórie netrénujú/nepretekajú podľa pravidiel (nástupca trénuje o rok dlhšie, nepreteká).
- Poradie podľa OVR, rovnaké OVR = rovnaké miesto, výsledky len vlastných juniorov, JSON bez atribútov.
- Zrušenie prihlášky najprv zapíše dlžný štart; kaskádové mazanie jazdca nie je blokované.
- Kalendár V2 (Tour v týždňoch 2, 4, 6, 8, 10) aktivovaný v testovacej DB; rollback migrácie 04 nechá tréning fungovať a migrácia sa dá nasadiť znova.
