# GAME_DESIGN — herné mechaniky (Cycling Manager)

> **Pozor (2026-11-19):** Hlavný dokument projektu je `docs/BIBLIA_PROJEKTU.md`. Tento súbor je detail a **časti sú zastarané** (napr. vzorec OVR v kap. 6 — platí model F4, C-083). Pri rozpore platí Biblia a `DECISIONS.md`.


Tento dokument zachytáva **iba to, čo je potvrdené** v kóde alebo v ratifikovaných dokumentoch. Nič tu nie je domyslené.

## Ako sa používa
- **Hierarchia zdrojov:** ratifikované dokumenty race enginu a komentáre v kóde > `DECISIONS.md` > tento súbor. Špecifikácia v9 je historický vstup, nie autorita (niektoré rozhodnutia sa neskôr zmenili).
- **Značky:** `[KÓD]` potvrdené v kóde (uvedený súbor), `[ENGINE]` rieši race engine (len odkaz), `[CHÝBA]` zatiaľ nezdokumentované, `[PLACEHOLDER]` číslo je dočasné.
- Pri konflikte alebo medzere sa pýtame vlastníka hry, nedomýšľame.
- Čísla balansu sú v kóde, nie tu. Tu je pravidlo a odkaz.

## 1. Ligy
- Poradie: rookie → amateur → continental → pro → elite. `[KÓD]` `apps/web/src/lib/leagues.ts`
- Viditeľné etapy kanonického 5-etapového Touru: rookie 3, amateur 4, continental 4, pro 4, elite 5 (schválené 2026-12-16, DECISIONS S17; predtým tu bolo continental 5, pro 5). Etapy nad limitom v UI **neexistujú** (nie sú zamknuté/šedé), povýšenie ich odhalí ako nový obsah. `[KÓD]`
- Počet Tourov na sezónu: **5** vo všetkých ligách `[SCHVÁLENÉ 2026-12-16]` (kód `maxSeasonTours` je ešte 3, zmena pri implementácii).
- Rookie je jediná funkčná liga. Sekcie Tím a Scouting sú dostupné od amateur vyššie, Trh jazdcov už od Rookie. `[KÓD]` `lib/navigation.ts`

## 2. Jazdec a atribúty
- 19 kanonických zručností: Performance 7 + Tactics 5 + Technique 6 + experience (podľa komentára v kóde). Presný zoznam: `lib/rider/config.ts`. `[KÓD]`
- Ďalšie vlastnosti spomínané v kóde: Trainability, Professionalism, Potential, Recovery, Energy/Fatigue. Ich pravidlá `[CHÝBA]`.
- Štartovací Rookie: základ 130 ± 5, šum na atribút ± 3, „tvar“ jazdca zvyšuje silnú stránku o 10 a znižuje slabú o 10 (komentár označuje ako rozhodnutie). Verzia generátora `starter-v1`. `[KÓD]`
- `breakawaySkill` (trvalá schopnosť jazdca) nie je to isté ako `BreakawayEffort` (príkaz v pretekoch v engine). Nezamieňať. `[KÓD]`
- Engine má 17 atribútov (`AttributeKey`); `breakawaySkill` a `wetHandling` v engine zatiaľ nie sú, ich zapojenie do simulácie je samostatná zmena na strane enginu. `[KÓD]`

## 3. Týždenný tréning
Zdroj: `lib/training/config.ts`. `[KÓD]`
- Jeden plán na jazdca a týždeň, jeden z dvoch typov:
  - **Performance:** zameranie je jeden zo 7 výkonnostných atribútov, intenzita určuje počet tréningov: ľahká 1, normálna 2, ťažká 3 za týždeň. Vzorec (Development Model V2): základ × trainability × professionalism × vek × zázemie × developmentRoomFactor × readiness × počet tréningov.
  - **Technical:** zameranie je jedna zo 6 techník, vždy presne 1 tréning, bez voľby intenzity. Jednoduchší vzorec (bez zázemia a bez Development Model V2). Tvrdý limit **+1 bod atribútu** na spracovaný plán.
- Tactics sa tréningom nezvyšuje, má rásť až cez budúci systém pretekových situácií. `[KÓD]`
- Kondícia a regenerácia: `lib/training/condition.ts`. Pravidlá `[CHÝBA]` (neprečítané).

### Pravidlá plánovania tréningu `[SCHVÁLENÉ 2026-11-15]` `[KÓD]` (migrácia 20261115_02)
- Plánuje sa vždy na nasledujúci herný týždeň; uzávierka nedeľa 24:00 UTC (= pondelok 00:00 UTC). Autoritatívny je SQL kalendár v UTC, klient neposiela sezónu ani týždeň.
- Potvrdený plán sa nedá zmeniť, prepísať ani zrušiť; na jazdca a týždeň je najviac jeden plán.
- 1. týždeň sezóny je prípravný (netrénuje sa), v ňom sa dá plánovať 2. týždeň. V 10. týždni sa neplánuje nič (nie na 1. týždeň novej sezóny).
- V týždni Touru sa netrénuje: tréning a Tour sa nemôžu prekrývať, kontrola na serveri v oboch smeroch.
- Bez plánu jazdec nezískava tréningové prírastky. Prirodzená regenerácia príde v ďalšom bloku.

### Schválené návrhy pre ďalšie bloky `[SCHVÁLENÉ 2026-11-15]` `[NEIMPLEMENTOVANÉ]` (podrobnosti C-040)
- **Denný tréning:** jednotky počas týždňa podľa intenzity, automaticky na serveri aj bez prihlásenia; ovplyvňujú energiu a únavu; týždenný rast sa nenásobí počtom jednotiek.
- **Regenerácia:** vrodený skrytý atribút, nemení sa, netrénuje sa; kondícia, fyzioterapeut a Recovery Center zlepšujú skutočnú regeneráciu, nie vrodenú hodnotu. Rozsah a koeficienty neschválené.
- **Premium skauting:** vlastný jazdec; potenciál, trénovateľnosť, regenerácia, profesionalita; komplexný 10 týždňov a výsledky naraz na konci; cielený = 1 atribút, 2 alebo 3 týždne (potvrdiť); výsledky ostávajú pri jazdcovi, vidí ich Premium, nie Free; presné hodnoty nikdy ku klientovi.
- **Rookie:** dva OVR limity (pri získaní nižší, pri ponechaní vyšší; 75/95 pracovné); prekročenie limitu ponechania = bez novej zmluvy, ak manažér ostáva v Rookie; pri postupe do Amateur si jazdca môže ponechať.
- **Kontrakty:** *(trvanie nahradené schváleným V1 v sekcii 12: 10 herných týždňov od nákupu, nie do konca sezóny)*; v prípravnom týždni prednostné právo na doterajšieho jazdca; jazdec môže žiadať vyšší plat; bez zmluvy odchádza ako voľný jazdec `[NEIMPLEMENTOVANÉ]`.
- **Sezónny prechod:** postupy/zostupy, podligy, nové tabuľky a Tour kalendár; história a schopnosti sa zachovávajú (nie reset). Výber Tour zatiaľ neurčený.

## 4. Zázemie (Facilities)
Zdroj: `lib/facilities/config.ts`, jediný kanonický zdroj všetkých efektov. `[KÓD]`
- 6 budov v kóde: training, recovery, scouting, technical, teamCenter, academy; stupnica 1–15, stropy líg 3/6/9/12/15, ostatné budovy najviac Team Center + 3. Zastarané „5 zariadení, úrovne 1–5“ nahradené podľa auditu `docs/zazemie/AUDIT_ZAZEMIA_V0210.md` (redizajn zázemia zatiaľ neschválený, všetky čísla sú `BALANCE_PLACEHOLDER`).
- **Training Center** (finálny model V1): ovplyvňuje iba Performance tréning. Kumulatívny, ale nesčítavaný: každá úroveň odomkne ďalšie vekové pásmo (17–23 / 24–27 / 28–31 / 32+), jazdec dostane iba násobok **svojho** pásma. Príklad z kódu: 20-ročný na L5 dostane presne 1.15.
- **Technical Center** je iný systém (technické riziko a servis bicykla), nezamieňať s Technical tréningom.
- Všetky ceny a číselné efekty sú `[PLACEHOLDER]`, ceny čakajú na systém Financie.

## 5. Preteky a Toury
- Obsah Tourov (názov, etapy, dĺžka, obtiažnosť flat/hilly/mountain/classics/mixed, dresy gc/points/mountain/youth): `apps/web/src/data/tours.ts`. Príklad: Danube Tour. `[KÓD]`
- Registrácia na Tour a výsledky: tabuľky `tour_registrations`, `race_results`. Pravidlá registrácie a bodovania `[CHÝBA]` (`data/scoring.ts`, `data/rewards.ts` neprečítané).
- Simuláciu pretekov rieši race engine `[ENGINE]`: `packages/race-engine/README.md`, `packages/race-engine/docs/DESIGN_GAPS.md`. Nekopírovať.
- Zapojenie enginu do web toku pretekov: neoverené `[CHÝBA]`.

## 6. Sezóny
- Prechod sezóny (starnutie) sa spracuje lenivo: pri prvom požiadavku po hranici sezóny cez `AppShell` → `ensureGameStateProcessed()`. Je idempotentný. `[KÓD]` `lib/gameState.ts`

### Celkové hodnotenie a radar jazdca `[SCHVÁLENÉ 2026-11-14/15]`
- Jazdec má jediné hodnotenie: Celkové hodnotenie (OVR) = Výkon × 0,50 + Taktika × 0,25 + Technika × 0,20 + Skúsenosti × 0,05, z nezaokrúhlených priemerov skupín, zaokrúhlené až na konci (škála atribútov, napr. 129). Rozvoj a stav jazdca doň nevstupujú. Samostatné skóre „Výkon" sa nezobrazuje. `[KÓD]` `overallRating()` v `lib/rider/score.ts`. Staré 0–100 skóre (`riderOverall`) sa už nezobrazuje.
- Radar na Jazdec → Prehľad: osi Výkon, Taktika, Technika, Skúsenosti, Rozvoj. Skupiny Výkon/Taktika/Technika/Rozvoj sa dajú rozbaliť (naraz jedna) na jednotlivé atribúty; Skúsenosti sú jeden bod.
- Rozvoj ukazuje iba odhad (rozsah) zo skautingu a označenie „odhad"; kým odhady neexistujú, je „Neznámy". Skutočné skryté hodnoty sa hráčovi neodhaľujú. `[KÓD]` `lib/rider/radar.ts`, `lib/rider/developmentEstimates.ts`
- Čaká na implementáciu: číselné skautingové rozsahy pre Potenciál, Trénovateľnosť, Profesionalitu a Regeneráciu (dnes iba hviezdičky pre Potenciál).

### Silné stránky jazdca `[SCHVÁLENÉ 2026-11-15]`
- Informačná karta na Jazdec → Prehľad: tri najvyššie viditeľné atribúty z Výkonu, Taktiky a Techniky (skutočné hodnoty, pri zhode stále poradie skupín), každý s krátkym vysvetlením pre preteky. Bez bonusov a bez porovnania s inými jazdcami.
- Nezapočítavajú sa: Skúsenosti, priemery, Celkové hodnotenie, skryté rozvojové atribúty, stav jazdca, vybavenie.
- Pretekársky profil = existujúci štýl jazdca + popis (vhodné typy tratí). Výpočet vhodnosti pre disciplíny v projekte neexistuje. `[KÓD]` `lib/rider/strengths.ts`, `components/rider/StrengthsCard.tsx`

## 7. Trh jazdcov, rebríčky, financie, tím
- Trh (`market_riders`, stránky `/transfers`), rebríčky (`/rankings`), Tím, Scouting, Financie, Personál: v kóde existujú stránky alebo tabuľky, **pravidlá neprečítané** `[CHÝBA]`. Systém Financie je podľa komentárov ešte pred dokončením.

## 8. Účty
- Premium: riadok v `premium_entitlements`, vždy overené na serveri, nikdy cez klientský príznak. Admin: `admin_users`, rovnaký vzor. `[KÓD]`

## 9. Dáta
Tabuľky v `supabase/schema.sql` (14): league_divisions, league_memberships (podligy V1), profiles, riders, tour_registrations, training_plans, admin_users, market_riders, premium_entitlements, race_results, player_facilities, bike_condition, season_transition_processing, rider_training_progress.

## 10. Ligy a podligy V1 `[SCHVÁLENÉ 2026-11-14]`
- Päť líg: Rookie, Amateur, Continental, Pro, Elite. Podliga má max. 50 hráčov; označenie `Rookie 1.1`, `Rookie 1.2`, ... Podligy v lige sú rovnocenné, číslo nevyjadruje silu. Elite má najviac jednu podligu Elite 1.1. Ostatné podligy vznikajú podľa potreby, žiadne prázdne vopred.
- Nový hráč začína v Rookie, v podlige s najnižším číslom, ktorá má voľné miesto; ak sú všetky plné, vznikne nová. Vstupuje do aktuálnej globálnej sezóny a týždňa. Do Tour, ktorá už začala, sa nemôže prihlásiť, pripravuje sa na ďalšiu.
- Technicky: tabuľky `league_divisions` a `league_memberships`, zaradenie funkciou `assign_my_league_division` (lenivo cez `AppShell`), kapacita chránená v databáze. Migrácia musí byť nasadená. `[KÓD]` `supabase/migrations/20261114_02_league_divisions.sql`
- Rebríčky → karta „Moja podliga“: len členovia, bez bodov a poradia (bodovanie neexistuje).
- Bezpečnosť: liga, podliga a sezóna vstupu sú len pod serverovou kontrolou (hráč ich nemôže meniť ani podvrhnúť); `league_memberships` je hlavný zdroj, `profiles.league` je synchronizovaná kópia. Hráč môže meniť len meno a jazyk. `[KÓD]` migrácie 01–03
- Zatiaľ neriešime: postupy/zostupy, neaktivitu a vyraďovanie, bodovanie a rovnosť bodov. `[CHÝBA]`

### Vyvažovanie podlíg na konci sezóny `[SCHVÁLENÝ KONCEPT – NEIMPLEMENTOVANÉ]`
- Na konci sezóny sa podligy jednej ligy vyvažujú podľa počtu aktívnych a neaktívnych hráčov. Príklad: Rookie 1.1 má 20 aktívnych + 30 neaktívnych, Rookie 1.2 má 40 aktívnych + 10 neaktívnych → po vyvážení má každá 30 aktívnych + 20 neaktívnych.
- Pravidlá: kapacita podligy ostáva 50. Účty ani členstvo sa nemažú len pre neaktivitu; hráč sa môže kedykoľvek vrátiť. Počas sezóny sa hráči medzi podligami nepresúvajú. Vyvažuje sa až po skončení sezóny, po postupoch a zostupoch. Cieľ: čo najrovnomernejší počet aktívnych hráčov pri čo najmenšom počte presunov. Platí pre Rookie, Amateur, Continental a Pro; Elite (jedna podliga) sa nevyvažuje.
- **Aktivita nie je definovaná.** Predbežný návrh (neschválený, neimplementovaný): 28 dní bez prihlásenia. `[CHÝBA]` Algoritmus vyvažovania zatiaľ neexistuje.

## 11. Majstrovstvá sveta V1 `[SCHVÁLENÝ KONCEPT – NEIMPLEMENTOVANÉ]`
Podrobné ID rozhodnutí: `DECISIONS.md` C-015 až C-021.
- **Základ:** každú sezónu v 6. týždni, samostatné MS pre každú ligu. Jeden jednodňový pretek (nie Tour) s kombinovaným terénom (rovina, kopce, stúpania); profil sa môže meniť podľa sezóny. Nezapočítavajú sa do limitu ligových Tour. Účasť je dobrovoľná, len na pozvánku. Národnosť zatiaľ nič neovplyvňuje.
- **Kvalifikácia:** koniec 4. týždňa, nemenný snapshot poradia podlíg (sezóna, liga, podliga, jazdec, manažér, poradie, body). Z každej podligy: 35 % oprávnených aktívnych jazdcov priamo + ďalších 15 % náhradníci, obe nahor; náhradníci max. do počtu zvyšných oprávnených. Príklady: 10→4+2, 20→7+3, 30→11+5, 40→14+6, 50→18+8.
- **Pozvánky:** pondelok 5. týždňa. Priamy: prijatie = garantované miesto, odmietnutie uvoľní miesto. Náhradník: prijatie = štartuje, ak sa miesto uvoľní; voľné miesto dostane najvyšší náhradník v poradí, ktorý už prijal; nerozhodnutého vyššieho nikto nepredbehne pred uzávierkou (miesto sa rezervuje). Po povýšení netreba nové potvrdenie.
- **Uzávierka:** piatok 5. týždňa, koniec dňa v UTC (presná hranica sa upresní pri implementácii). Nepotvrdené pozvánky vypršia = neúčasť; voľné miesta doplnia potvrdení náhradníci v poradí; ak ich je málo, štartovná listina ostane menšia. Nikto nejde bez súhlasu; odmietnutie ani nepotvrdenie sa nepenalizuje.
- **Šampionáty:** jazdci podlíg jednej ligy pretekajú spolu. Nad konfigurovateľnou kapacitou (predbežne 100) sa MS delia na MS Rookie A, B, C... rovnomerne podľa počtu aj poradia (80→1; 120→2×60; 250→3×83–84; 500→5×100). Každý šampionát má vlastného víťaza a titul; spoločné finále nie. Elite = 1 šampionát. Kapacita race enginu neoverená `[CHÝBA]`.
- **Dashboard:** pred kvalifikáciou (MS, týždeň 6, kvalifikácia na konci 4. týždňa) → priama pozvánka (gratulácia, poradie, termín, Prijať/Odmietnuť) → pozvánka náhradníka (poradie, podmienky, Prijať/Odmietnuť, „Čakáš na voľné miesto“) → po povýšení („Účasť potvrdená“) → po uzávierke (pridelený šampionát a termín, alebo „MS sa nezúčastníš“). MS sa zobrazujú v kalendári aj hráčom bez pozvánky.
- **Mimo rozsah:** simulácia MS, výsledky a tituly, dúhové dresy, odmeny/body, nové mechaniky tréningu/energie/regenerácie, olympiáda a ďalšie špeciálne preteky.
- **Závisí od:** líg a podlíg (V1 rozpracované), bodovania a rebríčkov, definície „oprávnený aktívny jazdec“, plánovaných úloh (cron) a overenia kapacity race enginu.

## 12. Kontrakty jazdcov a história kariéry V1 `[SCHVÁLENÉ 2026-11-16]` (podrobnosti C-050, otvorené O-013 až O-017)
- **Mladí jazdci na trhu:** vstup vo veku 17, na trhu môžu byť 17–20. Ak ho do konca obdobia, keď má 20, nikto nikdy nekúpil, ukončí kariéru a je úplne vymazaný (bez archívu a histórie). Platí iba pre jazdcov, ktorí nikdy nemali manažéra. `[PRIPRAVENÉ, NEAKTÍVNE]` `purge_unsold_young_market_riders()` (dry-run, nikým nevolaná). Generátor trhu zatiaľ vyrába 18–22 rokov (O-014).
- **Kontrakt:** každý novo zakúpený jazdec = 10 herných týždňov, týždeň nákupu je 1. týždeň, koniec = koniec 10. započítaného týždňa, prechod sezóny kontrakt neukončí (S2T1→S2T10, S2T4→S3T3, S2T10→S3T9). Globálny UTC kalendár a serverový čas; ukladá sa presný `expires_at`. `[KÓD]` migrácia 20261116_01 (nenasadená), `lib/contract/contract.ts`.
- **Stav:** `active` / `expired` (odvodený zo serverového času). Vypršanie zatiaľ nemá žiadny následok (plat, predĺženie, odchod, predčasné ukončenie, poplatky, postup/zostup: neriešené).
- **Vznik:** iba interná funkcia `start_rider_contract_internal()` v tej istej transakcii ako zmena vlastníka; klient nič nezapisuje. Trh zatiaľ nemá funkčný nákup, preto dnes kontrakt nevzniká nikomu; štartovací a existujúci jazdci kontrakt nemajú a nič sa im nedopočítava. `[CHÝBA]` nákup z trhu (O-013).
- **História jazdca:** udalosti `career_start` (pri prvom zakúpení) a `contract_signed`, s ligou a podligou manažéra v okamihu nákupu (uložené v `rider_acquisitions`, nemenné). História existuje len počas kariéry jazdca a maže sa s ním; výsledky a úspechy manažéra sú nezávislé (budúca Sieň slávy).
- **UI:** Jazdec → Kontrakt (stav, začiatok, koniec, trvanie, zostáva) a Jazdec → História (časová os). Zatiaľ bez počtu pretekov, etáp, víťazstiev, kilometrov (po implementácii Tour).

## Čo treba doplniť (potrebujeme od vlastníka)
1. Ktoré rozhodnutia zo špecifikácie v9 sa neskôr zmenili (a ako).
2. Pravidlá trhu, financií, personálu, tímu, scoutingu a rebríčkov.
3. Pravidlá bodovania a odmien v pretekoch.
4. Ladenie pre ligy vyššie ako Rookie.

## 13. Nákup jazdca z trhu a týždenná výmena `[SCHVÁLENÉ 2026-11-16]` (podrobnosti C-052, otvorené O-018 až O-021)
- Nákup je kedykoľvek (aj počas Tour a platného kontraktu), ale nevymení nič hneď: kúpený jazdec je rezervovaný, nikto iný ho nekúpi. Manažér má najviac jednu čakajúcu výmenu.
- Aktuálny jazdec dokončí prebiehajúcu Tour a tréningový týždeň. Výmena prebehne pri najbližšej týždennej uzávierke (nedeľa 24:00 UTC = pondelok 00:00 UTC): najprv sa uzavrie starý jazdec (preteky, výsledky, tréningy, rozvoj), potom výmena.
- Starý jazdec končí kontrakt a vracia sa na trh s rovnakou identitou, vekom, schopnosťami, skrytými atribútmi a históriou. Nový jazdec sa stáva aktívnym a dostane nový 10-týždňový kontrakt od týždňa skutočného prevzatia (nákup S2 T4 -> prevzatie S2 T5 -> kontrakt do konca S3 T4).
- Úspechy manažéra zostávajú manažérovi. Limity OVR podľa ligy majú prednosť pred platným kontraktom; čísla limitov nie sú určené. Funkcia je v databáze vypnutá, kým ju majiteľ nezapne.

## 14. Celoživotný rozvoj jazdcov — schválené základné pravidlá `[SCHVÁLENÉ 2026-11-16 — iba pravidlá, nie čísla]` (podrobnosti C-053, O-022)
- Absolútne maximum OVR je 215. Ciele (nie kvóty): približne 10 % mladých jazdcov dosiahne pri správnom dlhodobom manažovaní kariérne maximum 160+, približne 1 % prekročí 200, 215 je mimoriadne vzácne. Priemerný jazdec môže pri výbornom vedení dosiahnuť približne 160; to neznamená, že 160 je medián populácie.
- OVR nemá žiadny priamy vplyv na výsledok pretekov (rozhodujú atribúty, profil trate, pripravenosť, taktika, vybavenie, podmienky). OVR obmedzenia platia iba pre Rookie; o postupe rozhodujú výsledky manažéra.
- Päť skrytých atribútov (Potenciál, Trénovateľnosť, Profesionalita, Regenerácia, Vitalita) na škále 1–100, vrodené a nemenné počas kariéry.
- Každý jazdec má tri fázy fyzickej kariéry: rozvoj, vrchol a stagnácia, postupný pokles. Vitalita neurčuje jeden pevný vek poklesu; biologický profil sa vytvára pri generovaní jazdca. Taktika, technika a skúsenosti môžu rásť aj po fyzickom vrchole.
- Čísla (maximá atribútov, tempo rastu, pokles, koeficienty) sú zatiaľ **iba experimentálne** v simulácii `docs/TRAINING_LIFECYCLE_SIMULATION.md`; produkčné vzorce sa nemenia.

## 15. Bicykle, vybavenie a mechanik `[SCHVÁLENÉ 2026-12-16 — pravidlá a parametre; zatiaľ NEIMPLEMENTOVANÉ, bez cien]` (DECISIONS S11–S20; podklad `docs/sim-bicykel/ZAVER_NAVRHU_BICYKLE_A_MECHANIK_V029.md`)
- **Bicykel** patrí klubu (nie jazdcovi). 5 komponentov: rám, kolesá, plášte, brzdy, pohon; 10 úrovní každý. Nový manažér dostane starý oceľový bicykel, všetko L1. Ligový strop úrovne: Rookie 2, Amateur 4, Continental 6, Pro 8, Elite 10.
- **Výkon:** vyššia úroveň = mierne vyšší výkon, pomalšie opotrebovanie, dlhšia životnosť. Maximálny výkonnostný bonus kompletného bicykla L10 oproti L1: **3 %** (rozdelený podľa profilu etapy). Vybavenie nemení atribúty ani OVR jazdca. `[ENGINE]` `RiderSnapshot.setup`.
- **Technický stav a životnosť:** každý komponent má samostatný technický stav (0–100 % opotrebovania) a trvalú životnosť. Servis obnoví technický stav, nie životnosť. Opotrebovanie závisí od km a profilu etapy (brzdy výrazne pri zjazdoch), úrovne komponentu a mechanika. Pôvodné ciele (3-etapová Rookie Tour bez servisu): plášte/brzdy ≈ 90 %, kolesá/pohon ≈ 60 %, rám ≈ 30 %.
- **DNF:** dosiahnutie 100 % opotrebovania alebo vyčerpanej životnosti počas etapy = DNF z celej Tour. Bežné technické poruchy môžu stáť čas.
- **Životnosť pri vybavení primeranom lige (v Tour):** plášte ≈ 1 (spotrebný materiál, rezerva na ťažšiu Tour), brzdy 2–3, pohon 3–5, kolesá 5–8, rám 6–10; najodolnejšie vybavenie vrátane mechanika ≈ 2 sezóny (10 Tour). Životnosť nie je pevný počet Tour (km, profil, úroveň, mechanik).
- **Servis:** ručný aj automatický od Rookie (aj bez mechanika), medzi etapami. Automatický servis je **predikčný** s nastaviteľnou hranicou opotrebovania jednotlivých komponentov; predikcia používa iba očakávané opotrebovanie známej etapy, nie budúce náhodné výsledky (S18).
- **Nákup a výmena:** vždy ručné (pred Tour aj medzi etapami); žiadny automatický nákup ani výmena. Nový komponent (rovnaká/vyššia/nižšia úroveň, v rámci rozpočtu a ligového stropu) je 100 % stav aj životnosť; starý zaniká bez kompenzácie. Bez skladu a trhu s použitými.
- **Postup/zostup:** vybavenie z nižšej ligy musí umožniť dokončiť Tour aj po postupe (častejší servis a výmeny); pri zostupe sa komponenty nad stropom automaticky znížia na povolenú úroveň, zachová sa percentuálny technický stav aj percentuálna zostávajúca životnosť, bez kompenzácie; pôvodná úroveň sa pri postupe neobnoví.
- **Mechanik:** od Amateur; skúsenosti 1–100 %; pri 100 %: −20 % technické opotrebovanie, −20 % trvalé opotrebovanie, −35 % rizika porúch; lineárne podľa skúseností. Technické centrum je samostatná téma (technické zázemie), zatiaľ bez schválených bonusov.
- Čísla (kapacity životnosti, šum, poruchy, koeficienty) sú `[PLACEHOLDER]`: `tools/sim-bicykel/` (`life_cal_bd6.json`). Implementované dnes: iba zobrazenie stavu plášťov, bŕzd a pohonu + servis (C-054).

## 16. Zázemie a personál – návrh po v0.2.11 `[SCHVÁLENÝ RÁMEC 2026-12-16; ČÍSLA PRACOVNÉ; NEIMPLEMENTOVANÉ]`
Podklady: `docs/zazemie/AUDIT_ZAZEMIA_V0210.md`, `docs/sim-zazemie/REPORT_ZAZEMIE_PERSONAL_V0211.md`.
- **Schválené:** päť budov (Tímové centrum, Tréningové centrum, Regeneračné centrum, Technické zázemie, Mládežnícka akadémia); Skauting sa z herného návrhu odstraňuje (kód a DB zatiaľ nedotknuté; osud „Premium skautingu“ z §14 a odhadov Rozvoja je otvorený). Každá budova 15 úrovní od 1; ligové maximá 3/6/9/12/15; bonusy rastú plynulo, krivka akadémie ostáva; pri zostupe sa vybudovaná úroveň zachová a účinná sa obmedzí podľa ligy, pri postupe sa účinok obnoví; vyššie úrovne majú vyššie stavebné a prevádzkové náklady, prevádzka z vybudovanej úrovne (čísla až v ekonomike).
- **Tímové centrum:** Tréningové, Regeneračné a Technické zázemie najviac TC + 3; znižuje prevádzkové náklady ostatných budov; akadémia má nezávislý limit; pravidlá kapacity jazdcov a personálu sa ODSTRAŇUJÚ.
- **Pracovné maximá (úroveň 15, `BALANCE_PLACEHOLDER`):** Tréningové centrum +25 % pozitívne fyzické prírastky a −30 % prirodzený pokles fyzických atribútov (odporúčané ponechať); Regeneračné centrum +30 % regenerácia energie a +20 % odbúravanie únavy (prehodnotiť po zavedení záťaže z pretekov); Technické zázemie −30 % cena servisu, −40 % čakanie na sprievodné vozidlo, −30 % čas opravy (sprievodné vozidlo je súčasť zázemia, nekupuje sa; neznižuje DNF ani nezvyšuje rýchlosť); akadémia +20 % (schválené), bez kombinácie s Tréningovým centrom hlavného tímu.
- **Personál:** tréner +20 %, mechanik −20/−20/−35 % (schválené); fyzioterapeut +20 % energia a −20 % vznik únavy, športový riaditeľ (+20 % efektivita taktiky, −10 % zbytočná spotreba energie, −30 % taktická chyba, bez dvojitého započítania), lekár (−30 % riziko zranenia a choroby, −25 % dĺžka liečenia; neovplyvňuje regeneráciu ani tréning) – pracovné; bonusy rastú lineárne so skúsenosťami, neobsadená profesia = 0.
- **Overenie:** simulácia potvrdila Tréningové centrum 25/30 a trénera (spolu približne aditívne, +4,7 OVR vo veku 27). Regeneračné centrum, fyzioterapeut, Technické zázemie, športový riaditeľ a lekár nie sú v hre overiteľné: v hre chýbajú záťaž z pretekov, model porúch s pretekovým významom, zranenia, choroby a efektivita taktiky.

### 16.1 Rozhranie Zázemia (v0.2.12) `[IMPLEMENTOVANÉ V KÓDE, NENASADENÉ]`
Stránka Zázemie je jednoduchý manažérsky prehľad bez obrázkov a bannera: hlavný panel Tímového centra, panely Tréning, Regenerácia, Technické zázemie a (podľa pravidiel) Akadémia. Report: `docs/zazemie/REPORT_REDIZAJN_ZAZEMIA_V0212.md`.
- Hráč vidí iba úrovne svojej ligy (Rookie 1–3, Amateur 1–6, Continental 1–9, Pro 1–12, Elite 1–15); zamknuté úrovne, ich bonusy ani ceny sa nezobrazujú. Interne ostáva 15 úrovní.
- Pri limite Tímového centra +3 panel vysvetlí, čo treba vylepšiť; pri ligovom maxime hlási „Dosiahnuté maximum ligy". Po zostupe sa rozlišuje vybudovaná a účinná úroveň (o úrovne sa neprichádza).
- Zobrazené bonusy = `max × podiel krivky` zo spoločného zdroja `lib/facilities/designBonus.ts` (krivka 0/10/20/30/40/50/60/65/70/75/80/85/90/95/100 %). Iba rozvojový bonus akadémie je aktívny; ostatné účinky nesú štítok „Plánované".
- Zámerne nezobrazené, kým nie je ekonomika: ceny, zmena prevádzkových nákladov, úspora nákladov Tímového centra. Obsadenosť akadémie sa zobrazuje ako 0/3 až 3/3 (schválená kapacita 3 aktívni juniori spolu pre U19 aj U23, `ACADEMY_CAPACITY`). Bonusy najbližšej úrovne ostávajú viditeľné aj pri vypnutej ekonomike, ak sú v rámci limitov.
- Staré texty §4 o kapacitách Tímového centra a o Skautingu ako budove sú prekonané (S22).

