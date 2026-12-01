# Akadémia – bezpečné testovacie nasadenie s reálnou databázou

Cieľ: vyskúšať akadémiu osobne, na reálnom Supabase a reálnom Verceli, **bez toho, aby sa čokoľvek zmenilo pre hráčov na ostrej hre**.
Nič z tohto sa nerobí, kým to nepotvrdíš. Žiadne heslo ani kľúč nikomu neposielaj (ani mne); všetko ostáva vo tvojom Supabase / Vercel / správcovi hesiel.

## Prečo samostatný testovací projekt (a nie „zapnúť len pre seba“ na ostrej databáze)
- Vypínač `academy_settings.enabled` je **globálny**: po zapnutí by akadémiu videli všetci hráči. Zoznam testerov (zapnutie len pre teba) by bola nová funkcia, ktorú som nevytváral; ak ju chceš, napíš to a pripravím ju osobitne.
- Migrácie menia zázemie na stupnicu 1–15 a pridávajú tabuľky; na ostrej databáze to patrí až do samostatného, schváleného nasadenia.
- Preto: **nový, prázdny Supabase projekt + nový Vercel projekt** z tej istej vetvy kódu. Ostrá databáza a ostrý Vercel projekt sa nedotknú.

## Krok 0 – Ochrana ostrého Vercel projektu (urob PRVÉ, ešte pred pushom vetvy)
Vercel projekt: ostrý projekt → Settings → Git → **Ignored Build Step** → vyber „Run my Bash script“ a vlož:
```
if [ "$VERCEL_GIT_COMMIT_REF" != "main" ]; then exit 0; else exit 1; fi
```
(Vercel: exit 0 = build sa preskočí, exit 1 = build prebehne.) Tým sa z vetiev okrem `main` nebuduje nič, takže tvoja vetva sa nikdy nepripojí k ostrej databáze. Ulož.

## Krok 1 – Vetva v GitHub Desktop (nikdy nie do `main`)
1. GitHub Desktop → Current Branch → **New Branch** → názov `feature/prepinac-timov`, „Create branch based on: main“.
2. Rozbaľ `cycling-manager-akademia-finalny.zip` do priečinka projektu (prepíše súbory), v GitHub Desktop skontroluj zmeny.
3. Vlož commit text (súbor `COMMIT_prepinac_timov_final.txt`), **Commit to feature/prepinac-timov**, potom **Publish branch**.
4. Do `main` nič nezlučuj. `main` ostáva ostrou hrou.

## Krok 2 – Nový Supabase projekt
1. supabase.com → New project → názov `cycling-manager-test`, rovnaký región ako ostrý, silné heslo databázy ulož do správcu hesiel.
2. SQL Editor → New query → vlož **celý** súbor `supabase/staging/STAGING_01a_zaklad_databazy.sql` → Run. Čakaj na „Success“.
3. Nový query → `supabase/staging/STAGING_01b_migracie.sql` (všetky novšie migrácie 20261116_03 … 20261201_06 v správnom poradí) → Run. Ak je chyba, **neopakuj**; pošli mi text chyby (bez hesiel) a projekt radšej zmaž a založ nový (súbor sa po čiastočnom behu nesmie púšťať znova).
4. Nový query → `STAGING_02_zapnutie_akademie_len_test.sql` → Run. Zapne kalendár V2 a vypínač akadémie. **Len v testovacom projekte.** Výsledok má ukázať `true` a `true`.
5. Authentication → Providers → Email: pre pohodlné testovanie vypni „Confirm email“.
6. Project Settings → API: poznač si **Project URL** a **anon public key** (pre krok 3; nikam ich nepíš).

## Krok 3 – Nový Vercel projekt
1. Vercel → Add New → Project → vyber ten istý GitHub repozitár. Nastav rovnako ako ostrý projekt (Framework Next.js, rovnaký Root Directory; pozri jeho Settings → General).
2. **Settings → Git → Production Branch = `feature/prepinac-timov`.**
3. Settings → Environment Variables (pre všetky prostredia) – iba dve premenné aplikácie:
   - `NEXT_PUBLIC_SUPABASE_URL` = Project URL **testovacieho** projektu,
   - `NEXT_PUBLIC_SUPABASE_ANON_KEY` = anon key **testovacieho** projektu.
4. Deploy. Adresu testovacej aplikácie (napr. `cycling-manager-test.vercel.app`) vlož do Supabase test → Authentication → URL Configuration → Site URL a Redirect URLs.
5. Skontroluj: adresa testu sa líši od ostrej hry a ostrý Vercel projekt **nespustil** nový build.

## Krok 4 – Vlastné testovanie
1. V testovacej aplikácii sa zaregistruj (2–3 testovacie účty, napr. `ja+test1@…`) a raz sa prihlás.
2. Ligu účtu meň súborom `STAGING_03_presun_testera_do_ligy.sql` (uprav e-mail a ligu na začiatku, Run; výsledok ukáže ligu a typ akadémie).
3. Prejdi scenáre (stav pred každým kontroluj v SQL súbore 03 alebo v aplikácii):

| # | Scenár | Liga účtu | Očakávanie |
|---|--------|-----------|-----------|
| 1 | Rookie bez akadémie | rookie | žiadny prepínač, v Zázemí žiadna Akadémia, žiadne okno |
| 2 | Prvý postup | amateur | po obnovení okno „Odomkol si mládežnícku akadémiu!“ |
| 3 | „Možno neskôr“ | amateur | okno sa už neukáže; prepínač chýba |
| 4 | Založenie cez Zázemie | amateur | karta Akadémia v Zázemí s tlačidlom „Založiť akadémiu U23“; po založení sa objaví prepínač |
| 5 | Dvojklik na založenie | amateur | založí sa raz |
| 6 | Prepínanie hlavný tím ⇄ akadémia | amateur | iné menu, správny Domov; po novom vstupe (zatvor kartu, otvor stránku) sa otvorí naposledy vybraný tím |
| 7 | Prijatie kandidáta | amateur | Nové talenty → Prijať; Juniori ukážu karty |
| 8 | Amateur → Continental | continental | prepínač U19, nový kandidát U19, juniori U23 ostanú |
| 9 | Zostup | rookie | prepínač ostane (kým je junior), žiadni noví kandidáti |
| 10 | Posledný junior preč | rookie | prepínač zmizne |
| 11 | Opätovný postup | amateur | akadémia hneď prístupná, žiadne nové zakladanie |
| 12 | Priama adresa `/academy` bez práva | rookie bez juniorov | presmeruje na hlavný tím |
| 13 | Zázemie | amateur | stavba iba v Zázemí; akadémia ukazuje len info kartu a odkaz |
| 14 | Mobil | – | prepínač a menu v telefóne |

Pozor: tréning a preteky sa riadia **reálnym časom** (týždeň začína v pondelok 00:00 UTC, odhaľovanie po 70/140/210 dňoch). Výsledky pretekov uvidíš až po skončení Tour týždňa; urýchliť to sa dá len úpravou časov v databáze testovacieho projektu (pošli mi, čo chceš vidieť, pripravím bezpečný SQL).

## Krok 5 – Kontrola, že ostrá hra je nedotknutá
- Ostrá databáza: `select public.academy_enabled();` musí hlásiť, že funkcia neexistuje (migrácie tam nebehli).
- Ostrý Vercel: posledný nasadený commit je stále z `main`.
- Adresu testu nikomu nezdieľaj; je to len pre teba.

## Krok 6 – Po teste
- Spokojný → napíš „schvaľujem ostré nasadenie“. Ostré nasadenie je **osobitný krok**: záloha, diagnostika `PRED_NASADENIM_diagnostika.sql`, rozhodnutie o kalendári V2 (aktivácia je vedomý krok), migrácie 01–06 v poradí, kód, vypínač ostáva VYP, až potom rozhodnutie o zapnutí.
- Nespokojný → testovací Vercel projekt aj Supabase projekt jednoducho zmaž; ostrá hra sa nezmenila.

## Rollback (iba ostrá databáza, ak by sa niekedy nasadila): poradie od najnovšieho
`ROLLBACK_academy_founding` (06) → `ROLLBACK_academy_departure` (05) → `ROLLBACK_academy_junior_races` (04) → `ROLLBACK_academy_training` (03) → `ROLLBACK_academy_foundation` (02) → `ROLLBACK_facility_scale_15` (01); súbory sú v `supabase/diagnostics/academy/`. Overené na lokálnej databáze: všetkých 6 prebehlo bez chyby, zostalo 0 objektov `academy_*` a migrácie 02–06 sa dali nasadiť znova. Rollback maže dáta akadémie (juniorov, ponuky), preto ho rob až po zálohe.
