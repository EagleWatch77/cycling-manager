# Personál V1 – vek klubu a kvalita ponúk (overenie 2026-12-16)

## Schválené pravidlo
Maximum skúseností (kvality) ponúkaného personálu závisí od **skutočného veku konkrétneho klubu**: prvých 10 dokončených týždňov 1–20 %, ďalších 10 týždňov 1–40 %, potom 1–60 %, 1–80 % a po 40 dokončených týždňoch 1–100 %. Nový klub nesmie dostať lepší personál len preto, že vznikol v neskoršej globálnej sezóne.

## Čo sa zistilo
- Zdroj dátumu: `profiles.created_at` (stĺpec `not null default now()`, nastaví ho trigger pri registrácii; klient ho meniť nemôže). Používa sa od začiatku, nie dátum kalendára hry.
- **Nový klub** má vždy vek 0 (testované: klub registrovaný 2026-12-02 je v čase 2026-12-14 stále sezóna 1 a ponúka 1–20 %), bez ohľadu na globálnu sezónu.
- **Chyba v prvej verzii (opravená):** veková funkcia používala rovnaký výpočet ako zamestnanci (`staff_full_weeks`), ktorý sa **orezáva na začiatok kalendára 2026-08-17**. Klub zaregistrovaný pred týmto dňom by sa preto javil mladší (napr. registrácia 2026-06-01: skutočných 27 týždňov = sezóna 3, kód dával 17 týždňov = sezóna 2). Chyba teda **nikdy nedávala lepší personál, len horší** starším účtom. Predtým som to v reporte opísal ako „vek sa počíta od začiatku kalendára“, čo bolo pre účty pred 2026-08-17 správne len ako popis chyby.
- **Oprava:** nová funkcia `staff_club_full_weeks(created, at)` v migrácii `20261202_07` počíta dokončené týždne od skutočnej registrácie na pondelkovej mriežke (Pondelok 00:00 UTC) bez orezania. Prvá hranica je prvý pondelok 00:00 UTC v čase registrácie alebo po ňom; registrácia presne v pondelok o 00:00 počíta ten týždeň. Pred prvou hranicou je vek 0.
- Zamestnanci (`staff_full_weeks`) sa **ďalej** počítajú od najatia a nemôžu začať pred kalendárom (najatie pred 2026-08-17 neexistuje), tam je orezanie správne.

## Pravidlo „dokončený týždeň“
Klub zaregistrovaný v strede týždňa začne počítať od najbližšieho pondelka, takže 10. týždeň dokončí o 0–6 dní neskôr ako presných 70 × 24 h. Je to rovnaká mriežka, akú používa celá hra (tréning, kontrakty, sponzori). Ak chceš presných 70 dní od registrácie, je to malá zmena jedinej funkcie, ale mení to schválenú „herný týždeň“ logiku, preto som ju nemenil.

## Testy
`supabase/tests/staff.test.sh`, sekcia 5b2 (10 nových kontrol): 9/10/39/40 dokončených týždňov, klub registrovaný pred začiatkom kalendára, registrácia presne v pondelok, veľmi starý klub, nový klub v tej istej chvíli. Najprv zlyhali presne 3 kontroly (pôvodná chyba), po oprave prešli. Staršie kontroly vekových hraníc (sekcia 5b) bežia ďalej.

## Staršie účty v produkcii (otvorené, čaká na diagnostiku)
Neviem, aké hodnoty `profiles.created_at` majú existujúce účty. Riziká:
1. Ak boli profily niekedy hromadne vytvorené alebo dopĺňané (backfill) k jednému dňu, ich `created_at` je neskorší než skutočná registrácia, takže by boli **mladšie**, nie staršie.
2. Dátum v budúcnosti by dal klubu vek 0.
Diagnostický skript teraz hlási (len agregáty): najstarší účet, počet účtov, počet registrovaných pred 2026-08-17 a počet účtov s `created_at` v budúcnosti (FAIL).
**Navrhované riešenie, ak diagnostika ukáže nedôveryhodné dátumy:** ručne (SQL, po tvojom schválení) upraviť `profiles.created_at` jednotlivých účtov podľa skutočnej registrácie z `auth.users.created_at`; žiadnemu účtu sa **neprideľuje automaticky vek celej hry**.

## Ak už bola migrácia 07 spustená na testovacom projekte
Je idempotentná (`create or replace`): stačí ju spustiť znova (alebo znova celý `STAGING_01b`). Diagnostika inak ohlási migráciu 07 ako čiastočnú (chýba `staff_club_full_weeks`).
