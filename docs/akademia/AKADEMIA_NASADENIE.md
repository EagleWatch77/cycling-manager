# Akadémia – presný postup nasadenia

**Nič z toho zatiaľ nerob, kým nepotvrdíš report.** Akadémia sa po nasadení neukáže (vypínač je VYP).

## 0. Pred začiatkom
1. Supabase → Project Settings → Backups: over, že existuje čerstvá záloha (alebo urob exportnú zálohu databázy).
2. **Diagnostika (len na čítanie):** SQL editor → vlož celý `supabase/diagnostics/academy/PRED_NASADENIM_diagnostika.sql` → Run. Skontroluje kompatibilitu databázy s migráciami, existujúce funkcie, kalendár V2 a aktuálne úrovne zázemia. Výsledok mi pošli; nič nemení.
3. Kalendár: `select public.game_calendar_info();` – tour má byť v týždňoch 2, 4, 6, 8, 10. Preteky juniorov (migrácia 04) ho čítajú z `tour_schedule`.

## 1. Poradie (riziko R1)
Migrácia 01 zmení úrovne zázemia na stupnicu 1–15 a nový kód to očakáva, starý kód nie. Preto ich spusti tesne za sebou v kľudnom čase (pár minút):
1. Supabase → SQL Editor → New query → vlož celý obsah `supabase/migrations/20261130_01_facility_scale_15.sql` → Run.
2. To isté so `20261130_02_academy_foundation.sql`.
3. To isté so `20261130_03_academy_training.sql`.
4. To isté so `20261130_04_academy_junior_races.sql`.
5. To isté so `20261130_05_academy_departure.sql`.
6. To isté so `20261201_06_academy_founding.sql` (stav „akadémia založená“; existujúce dáta akadémie zapíše ako založené).
7. Hneď potom nasaď kód (bod 2).
Súbory spúšťaj vždy v tomto poradí. Ak niektorý starší spustíš znova, spusti potom znova aj všetky novšie (nahrádzajú niektoré funkcie).
Každý súbor je v jednej transakcii: pri chybe sa nič nezmení. Súbory sú opakovateľné.

Kontrola po migráciách (SQL editor):
```sql
select public.academy_enabled();                       -- false
select count(*) from public.academy_countries;         -- 16
select max(training_level), max(academy_level) from public.player_facilities;  -- max 15, akadémia 1
```

**Rollback (poradie od najnovšieho):** `ROLLBACK_academy_founding` (06) → `_departure` (05) → `_junior_races` (04) → `_training` (03) → `_foundation` (02) → `ROLLBACK_facility_scale_15` (01) v `supabase/diagnostics/academy/`. Maže dáta akadémie – len po zálohe.
**Kalendár V2:** migrácie ho NEaktivujú. Diagnostika ukáže, či je aktívny; aktivácia (`select public.activate_game_calendar_v2();`) je samostatné rozhodnutie pred zapnutím akadémie.
**Najprv testovacie prostredie:** `AKADEMIA_TESTOVACIE_NASADENIE.md`.

## 2. Kód
GitHub Desktop: rozbaľ ZIP do priečinka projektu (prepíše súbory), skontroluj zmeny, vlož commit z odpovede (Summary + Description), Commit, Push. Vercel nasadí sám.

## 3. Po nasadení (vypínač zostáva VYP)
- Zázemie ukáže stupnicu /15 a kartu Akadémia; vylepšovanie je zamknuté (nová ekonomika neexistuje).
- Prepínač tímov, okno „Odomkol si akadémiu“ a stránky akadémie sa nezobrazia (vypínač je VYP); hlavné menu je nezmenené.

## 4. Zapnutie na test (až keď sa rozhodneš)
```sql
update public.academy_settings set enabled = true;
```
Vypnutie: `update public.academy_settings set enabled = false;`
Vylepšovanie budov pre bežných hráčov (nie je schválené, nerob): `update public.facility_settings set upgrades_enabled = true;`

## 5. Návrat späť
Najprv `supabase/diagnostics/academy/ROLLBACK_academy_departure.sql` (odídení juniori sa NEMAŽÚ), potom `ROLLBACK_academy_junior_races.sql`, potom `ROLLBACK_academy_training.sql`, potom `ROLLBACK_academy_foundation.sql` (zmaže akadémiu a jej dáta), potom `ROLLBACK_facility_scale_15.sql` (úrovne ÷3; odmietne, ak sa úrovne už nedajú vrátiť). Rollback kódu: vráť commit v GitHub Desktop. Pri vážnom probléme obnov zálohu.
