# Krok A – postup (len kontrola a záloha, nič sa nemení)

**Čo tento krok je:** kontrola produkčného prostredia a úplná záloha databázy. **Čo NErobíš:** žiadna migrácia, žiadny push do `main`, žiadna zmena vypínačov, žiadna zmena vo Verceli. Všetky SQL súbory nižšie len čítajú.

Hesla, kľúče ani adresu databázy **nikam nepíš do chatu**. Heslo píšeš len do čierneho okna skriptu zálohy.

Celé to trvá cca 1–2 hodiny (väčšina je záloha a inštalácia PostgreSQL 17). Rob to vo chvíli, keď nikto nehrá (v produkcii je jeden účet: tvoj, takže stačí, že hru počas kroku neotvoríš).

---

## A1 – Ktorý web beží (Vercel + GitHub Desktop), 5 minút
1. Vercel → tvoj projekt `cycling-manager` → **Deployments**.
2. Nájdi riadok s menovkou **Production** (aj „Current“) a pozri **commit** (krátky kód, napr. `02fd668`) a stav **Ready**.
3. V GitHub Desktop → **History** nájdi ten istý kód.
4. **Očakávané:** `02fd668` (správa „delete“) alebo novší. Zapíš si ho.
5. Ak je tam niečo staršie (napr. `5c3c05f` alebo `0cafb87` bez nasledujúcich), napíš mi: nepokračuj ďalej k migráciám.

## A2 – Záloha (balík `tool/supabase-backup`, ~30–60 minút)
Podrobný návod s obrázkovým postupom je v `tool/supabase-backup/NAVOD_zaloha_Windows.md`. Skrátene:
1. **Nainštaluj PostgreSQL 17 alebo novší** (postgresql.org → Download → Windows → EDB installer). Dôležité: produkcia je **PostgreSQL 17.12**, staršie nástroje (15, 16) skript odmietne. Nechaj zaškrtnuté *PostgreSQL Server* a *Command Line Tools*. Heslo, ktoré si zvolíš pri inštalácii, je len pre tvoj počítač.
2. Zložku `tool/supabase-backup` skopíruj **mimo** projektu (napr. `C:\Users\TVOJE_MENO\Downloads\zaloha-windows`; nie do `Documents\GitHub` ani do OneDrive).
3. Dvojklik `00_over_nastroje.cmd` → na konci „nástroje na zálohu sú v poriadku“, verzia nástrojov 17+.
4. Supabase → produkčný projekt → **Connect** → **Session pooler**: z reťazca si prečítaj host, port 5432, používateľa `postgres.xxxxxxxx`, databázu `postgres`. Heslo databázy si pamätáš (alebo ho obnov v Project Settings → Database, ale pozor: nové heslo platí pre všetko).
5. Dvojklik `01_zaloha.cmd` → zadaj údaje (heslo sa pri písaní nezobrazuje). Na konci: „ZÁLOHA VYTVORENÁ, ale ešte NIE JE OVERENÁ“ – to je správne.
6. Dvojklik `02_over_zalohu.cmd` → **cieľ: zelené „ZÁLOHA DATABÁZY JE ÚPLNÁ A OVERENÁ“.**
7. Dvojklik `03_skusobna_obnova.cmd` (obnova len do tvojho lokálneho PostgreSQL, nikdy do Supabase; heslo = lokálne z kroku 1) → **cieľ: zelené „SKÚŠOBNÁ OBNOVA: ÚPLNÁ ZHODA“**, na otázku o zmazaní dočasnej databázy odpovedz `a`.
8. Priečinok zálohy (`C:\Users\TVOJE_MENO\SupabaseZalohy\cycling-manager\…`) skopíruj aj na USB / šifrované úložisko. **Nikdy** nie do GitHub Desktop (po zálohe tam nesmie pribudnúť žiadna zmena).

**Ak výsledok nie je zelený** (žlté „čiastočná“ / „neúplne overená“, červené „neplatná“): migrácie sa nezačínajú. Pošli mi text z okna (skontroluj, že v ňom nie je heslo). Balík bol overený len na Linuxe, takže pri prvom behu na Windows 11 a Supabase môže skúšobná obnova hlásiť rozdiely kvôli rozšíreniam Supabase; v `chyby_obnovy.txt` bude zoznam, ktorý spolu posúdime.

## A3 – Tri diagnostiky (Supabase → SQL Editor, ~10 minút)
Každý súbor otvor v GitHub Desktop / Poznámkovom bloku, skopíruj **celý** obsah do SQL Editora (nový prázdny dotaz) a klikni **Run**. Všetky sú len čítanie.
1. `supabase/diagnostics/PRODUKCIA_DIAGNOSTIKA_LEN_CITANIE.sql`. Posledný súhrnný riadok: **0 FAIL**. Očakávaš teraz **23 WARN** (po oprave očakávania pre tri živé vypínače; pôvodných 26 minus 3). WARN sú: história migrácií, 8 nenasadených migrácií, 3 chýbajúce nastavenia, 6 + 4 chýbajúce tabuľky, `staff_bonus`. Tri vypínače Tréning V2, Stav jazdca, Kalendár V2 majú byť **OK** (ZAP).
2. `supabase/diagnostics/academy/PRED_NASADENIM_diagnostika.sql`. **Musí byť 0 FAIL** (overuje, že tréningové funkcie v produkcii majú presne ten text, ktorý migrácia `_01` upravuje).
3. `supabase/diagnostics/staff/PRED_NASADENIM_diagnostika_personal.sql`. Bez FAIL.
Pri akomkoľvek FAIL: **stop**, pošli mi výsledok (stĺpce tabuľky môžeš skopírovať, v nich nie sú heslá).

## A4 – Otlačok tabuliek „pred“ (~5 minút)
1. `supabase/diagnostics/nasadenie/01_OTISK_TABULIEK_LEN_CITANIE.sql` → Run.
2. Výsledok ulož: v SQL Editore **Export → CSV** (alebo skopíruj do súboru) do priečinka zálohy mimo Gitu, názov napr. `otlacok_PRED.csv`. Zapíš si čas.
3. Medzi touto chvíľou a prípadnými migráciami **neotváraj aplikáciu**: hra nemá cron, dáta sa menia len pri návšteve webu.

## A5 – Testovací Supabase projekt je samostatný (kontrola, nič nezapínaš)
Ešte ho nemusíš vytvárať. Vytvoríš ho v kroku B po mojom schválení. Teraz iba potvrď, že si vieš zabezpečiť:
- nový Supabase projekt s **inou adresou** (iný „project ref“) ako produkcia,
- jeho kľúče pôjdu **len** do Vercelu → Settings → Environment Variables → prostredie **Preview** (alebo lokálny `.env.local`), **nikdy** do Production,
- produkčné premenné vo Verceli sa nemenia.

---

## Čo mi pošleš po kroku A
- Commit z Vercelu (A1).
- Výsledok A2: ktoré zelené hlásenia si dostal (02 a 03), prípadne text z okna.
- A3: súhrnný riadok z diagnostiky 1 (počet OK/WARN/FAIL) a „0 FAIL“ z druhej a tretej.
- A4: potvrdenie, že otlačok je uložený.

Potom **čakám na tvoje schválenie ďalšieho kroku** (B testovací projekt, potom až C produkcia). Do tej doby nič nenasadzujem.
