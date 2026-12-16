# CURRENT_TASK (prepísané 2026-12-16, krok A + simulácie trénera a bicyklov)

**Stav:** schválená je iba **príprava kroku A** (kontrola produkcie + záloha). Vetva `feature/krok-a` nad `origin/main` (`02fd668`), nepushnuté. Žiadna zmena produkcie. Produkčné migrácie, push do `main` a zapnutie funkcií **nie sú schválené**.

## Skutočný stav produkcie (diagnostika 2026-12-16: 59 OK, 26 WARN, 0 FAIL; PostgreSQL 17.12)
- 26 WARN = 1 chýba história migrácií + 8 nenasadených migrácií + 3 chýbajúce nastavenia (`academy_settings.enabled`, `staff_settings.enabled`, `facility_settings.upgrades_enabled`) + 3 živé vypínače ZAP (zámerne) + 6 tabuliek akadémie + 4 kontroly tabuliek personálu + 1 funkcia `staff_bonus`. Po oprave očakávania vypínačov: 23 WARN.
- ZAP (ponechať): Tréning V2, Stav jazdca, Kalendár V2. VYP: ekonomika sponzorov, nákup a výmena jazdcov. Akadémia a personál sa zapnú neskôr len v testovacom prostredí.
- Dáta: 1 účet (od 2026-09-04), 100 jazdcov na trhu, 6 ponúk sponzorov, 0 výsledkov; všetky tabuľky `public` majú RLS.
- Produkčný web = `02fd668` (nový web nad starou DB; Zázemie ukazuje 1–5 na stupnici 1–15).
- Nenasadených je 8 migrácií `20261130_01` … `20261202_08`.

## Hotové
- Stabilizácia a audit sú uzavreté. Plán `docs/NASADENIE_8_MIGRACII_PLAN.md` (7 triggerov, rollback DB + web, záloha, otlačok, samostatný test. projekt).
- Postup pre majiteľa: `docs/KROK_A_POSTUP.md`.
- Skúška upgradu `supabase/tests/upgrade_rehearsal.test.sh` **71/0 na PG16 aj PG17.12**; celý SQL balík 30/30 na PG16 a PG17.12; test `sponsors_generator` ošetrený proti náhodnosti.

## Simulácia trénera (hotová, nič nezapojené do hry)
Výsledky a odporúčanie: `docs/sim-trener/SIMULACIA_TRENER_VYSLEDKY.md` (kód `tools/sim-trener/`). Odporúčanie 20 % (okno 20–25 %); definitívny bonus ešte NIE JE rozhodnutý, `staff_bonus` ostáva neutrálny. Technické nasadenie akadémie a personálu je odložené.

## Bicykle, vybavenie, mechanik (simulácia hotová, nič neimplementované)
Prehľad: `docs/bicykle-vybavenie/PREHLAD_BICYKLE_A_VYBAVENIE.md`. Simulácia výkonu na reálnom engine, opotrebovania, životnosti, servisu/DNF a mechanika: `docs/sim-bicykel/SIMULACIA_BICYKEL_VYSLEDKY.md` (tabuľky `tabulky.md`, grafy, kód `tools/sim-bicykel/`). Pravidlá a zmeny (zostup, DNF) v DECISIONS S12–S14, otvorené O-033. Odporúčanie: bonus bicykla 3 %, stredná životnosť, auto servis 40 % (Rookie 50 %), mechanik 20/20/35 %. Definitívne hodnoty čakajú na majiteľa.

## Čaká na majiteľa
0. Rozhodnúť o parametroch bicykla a mechanika (O-033) a o zostupe (absolútna/pomerná životnosť).
1. Vykonať krok A podľa `docs/KROK_A_POSTUP.md` a poslať výsledky (commit z Vercelu, zelené 02/03 zálohy, súhrn diagnostík).
2. Potom výslovne schváliť ďalší krok (B testovací projekt; až potom C produkcia).

## Nezačaté (zámerne)
Zapnutie akadémie/personálu, nové bonusy, redizajn Zázemia, Skauting, implementácia bicyklov a vybavenia, ekonomika, napojenie pretekového enginu, ďalšie audity.
