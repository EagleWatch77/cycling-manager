# Personál V1: postup testovacieho nasadenia a rollbacku

**Nič z tohto nie je nasadené.** Produkčnú databázu ani produkčný web nemeníš. Vypínač personálu `staff_settings.enabled` je po migrácii VYP a je nezávislý od vypínača akadémie.

## Čo potrebuješ
Rovnaký testovací Supabase a Vercel projekt, aký si vytvoril pre akadémiu (postup `docs/akademia/AKADEMIA_TESTOVACIE_NASADENIE.md`, kroky 1 až 5 sú rovnaké). Vetva: `feature/personal-v1` (obsahuje aj akadémiu a prepínač tímov).

## Poradie v testovacom projekte (Supabase → SQL Editor, každý súbor celý)
Ak testovací projekt ešte nemáš, vyplň ho súbormi z `supabase/staging/` v tomto poradí:
1. `STAGING_01a_zaklad_databazy.sql`
2. `STAGING_01b_migracie.sql` (obsahuje aj nové migrácie `20261202_07` a `_08`)
3. `STAGING_02_zapnutie_akademie_len_test.sql` (voliteľné: personál funguje aj bez akadémie)
4. `STAGING_04_zapnutie_personalu_len_test.sql` (zapne personál, **iba pre testovací projekt**)
5. `STAGING_03_presun_testera_do_ligy.sql` (presun testovacieho účtu do ligy, aby si videl všetky ligy)

Ak už testovací projekt s akadémiou máš, stačí spustiť samostatne `supabase/migrations/20261202_07_staff_foundation.sql`, potom `20261202_08_staff_league_hook.sql`, potom `STAGING_04`.

Pred migráciou aj po nej môžeš spustiť read-only diagnostiku `supabase/diagnostics/staff/PRED_NASADENIM_diagnostika_personal.sql` (jedna tabuľka OK / INFO / WARN / FAIL; nič nemení).

## Čo si vyskúšať osobne
1. Rookie: dostupný je iba Tréner, ostatné profesie majú zámok a ligu odomknutia. Najať tréner z trhu, pozrieť si skúsenosti a predbežný plat.
2. `STAGING_03`: presunúť účet do Continental, najať Mechanika, Fyzioterapeuta a Športového riaditeľa, vyskúšať Vymeniť (porovnanie, rozdiel nákladov, upozornenie na definitívny koniec).
3. Prepustiť zamestnanca (upozornenie, potvrdenie). Po obnovení stránky nie je na trhu späť.
4. Presunúť účet späť do Amateur: Fyzioterapeut a Športový riaditeľ definitívne odídu, na stránke Personál je oznámenie. Pri návrate do Continental sa nevrátia, treba najať nových.
5. Nedeľná obnova ponúk (00:00 Bratislava): ponuky sa vymenia. Obnovenie stránky nič nemení.
6. Skúsenosti rastú o 2 body za CELÝ herný týždeň (pondelok 00:00 UTC). Výsledok uvidíš až po prechode týždňa; pre rýchlu kontrolu sleduj stĺpec „Odpracované týždne“. Simulácia je v `SIMULACIA_PERSONALU.md`.

## Rollback (poradie je dôležité)
Personál sa vracia PRED akadémiou (používa jej tabuľky mien):
1. `supabase/diagnostics/staff/ROLLBACK_staff_league_hook.sql`
2. `supabase/diagnostics/staff/ROLLBACK_staff_foundation.sql` (**zmaže všetky tabuľky personálu**, vrátane zamestnancov a ponúk)
3. Až potom, ak treba, rollbacky akadémie v poradí 06 → 05 → 04 → 03 → 02 → 01 (`supabase/diagnostics/academy/`).

Overené v teste: po rollbackoch 08 a 07 nezostane žiadna tabuľka, funkcia ani spúšťač personálu, objekty akadémie sú nedotknuté, zmena ligy funguje aj bez spúšťača personálu a migrácie 07 a 08 sa dajú nasadiť znova (aj opakovane).

## Poistky
- Vypínač personálu je VYP, kým ho nezapneš (`update public.staff_settings set enabled = true;`). Pri VYP sa na `/staff` zobrazuje pôvodná prázdna stránka.
- Zapnutie na ostrej databáze sa nerobí v tomto kroku. Vypínač je globálny, takže by sa personál zapol všetkým hráčom naraz. Zoznam testerov by bola nová funkcia a potrebuje samostatné schválenie.
- Žiadne finančné odpočty. Platy sú predbežné a v rozhraní tak označené.
- Zázemie, Financie a Dashboard sa nemenia.
