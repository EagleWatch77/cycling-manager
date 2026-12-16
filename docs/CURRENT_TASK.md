# CURRENT_TASK (prepísané 2026-12-16, krok A + simulácie + audit zázemia + návrh zázemia v0.2.11 + rozhranie v0.2.12)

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

## Bicykle, vybavenie, mechanik – NÁVRH UZAVRETÝ (nič neimplementované)
DECISIONS S17–S21, `GAME_DESIGN.md` §15, `docs/sim-bicykel/ZAVER_NAVRHU_BICYKLE_A_MECHANIK_V029.md`. Potvrdené: koeficient bŕzd pri zjazdoch 6, manuálna výmena aj medzi etapami, predvolená hranica auto-servisu 80 % + predikčná ochrana.

## Audit zázemia v0.2.10 – HOTOVÝ (iba audit)
`docs/zazemie/AUDIT_ZAZEMIA_V0210.md` (+ screenshoty, obrázky budov).

## Finalizácia návrhu zázemia a personálu v0.2.11 – HOTOVÁ (iba návrh a simulácie, nič neimplementované)
Report: `docs/sim-zazemie/REPORT_ZAZEMIE_PERSONAL_V0211.md`; tabuľky, grafy, dáta v `docs/sim-zazemie/`; skripty `tools/sim-zazemie/`. Zapísané: DECISIONS S22–S24, A-02; `GAME_DESIGN.md` §16. Odporúčanie: TC 25/30 ponechať; RC a fyzioterapeuta prekalibrovať až po zavedení záťaže z pretekov; Technické zázemie nezvyšovať; riaditeľ a lekár nie sú overiteľné.

## Redizajn rozhrania Zázemia v0.2.12 (+ oprava v0.2.12.1: obsadenosť akadémie 0/3–3/3) – schválený, HOTOVÝ v kóde (lokálny commit, nenasadené)
Nové panely bez obrázkov, ligové zobrazenie úrovní, potvrdzovacie okno, odstránený Skauting z navigácie a Zázemia (`/scouting` presmeruje). Report, snímky: `docs/zazemie/REPORT_REDIZAJN_ZAZEMIA_V0212.md`, `docs/zazemie/snimky_v0212/`. Testy: 80/80 súborov, typecheck, i18n (7 jazykov), build OK. DECISIONS S25, A-03; `GAME_DESIGN.md` §16.1. Nič nepushnuté, žiadne migrácie.

## Čaká na majiteľa
0. Skontrolovať v0.2.12 (snímky + report) a rozhodnúť otvorené otázky z jeho §5.
1. Rozhodnúť otvorené otázky z reportu v0.2.11 (kap. 10): osud Premium skautingu, prenos únavy z Tour do tréningu, náklady po zostupe, krivka úrovní, model porúch, zranenia/choroby/taktické chyby.
2. Vykonať krok A podľa `docs/KROK_A_POSTUP.md` a poslať výsledky; potom výslovne schváliť krok B (testovací projekt).

## Nezačaté (zámerne)
Napojenie nových bonusov zázemia do hry, databázové odstránenie Skautingu, ceny, zapnutie akadémie/personálu, implementácia bicyklov a vybavenia, ekonomika, napojenie pretekového enginu.
