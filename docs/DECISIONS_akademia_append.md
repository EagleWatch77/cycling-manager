## Mládežnícka akadémia (2026-11-30, etapy 1–4)
- O-A1 dočasné mapovanie účinkov budov: účinná úroveň = clamp(úroveň/3, 1..5). O-A4: existujúce úrovne ×3, noví manažéri 1. O-A5: vylepšovanie zablokované (`facility_settings.upgrades_enabled`=false), ceny neexistujú.
- O-A2 kandidáti sa generujú v SQL (`academy_generate_candidate`, zdroj `gen_random_uuid()`), klient posiela len id ponuky; skryté hodnoty v tabuľkách bez grantov.
- O-A8 tréner 1,00; O-A9 pripravenosť 100 %, bez únavy a bez Training Center bonusu. TESTOVACIE hodnoty sú len v `academy_config` + `lib/academy/config.ts` (parita testovaná).
- Odhaľovanie po 70/140/210 skutočných dňoch. Vek juniora sa odvodzuje zo sezón. Prvý trénovaný týždeň = prvý týždeň začínajúci po prijatí.
- Dlžné udalosti sa spracujú PRED zmenou parametra (hook `process_manager_events_before_change`, trigger na `profiles.league`, prepustenie) – bez spätných bonusov.
- Kalendár Tour: repozitár má V2 (2,4,6,8,10); produkcia neoverená.
- Etapa 5 (2026-12-01): juniorské preteky – len skutoční juniori, žiadni počítačoví jazdci; junior štartuje na Tour, na ktorú je hlavný jazdec manažéra prihlásený pred začiatkom týždňa Tour; automaticky. Skúsenosti +2 dokončená / +1 nedokončená / 0 nenastúpil (`academy_config.experience_per_tour`). Dnf/dns bez mechaniky: každý štartujúci dokončí. Poradie = OVR po týždni (TESTOVACIE, na schválenie). Zrušenie prihlášky najprv dospracuje dlžné týždne. Nástupca (etapa 6) trénuje dlhšie, nepreteká (`is_successor`).
- Zmena ligy pri chybe spracovania dlžných tréningov sa ruší (fail-closed), aby nevznikli spätné bonusy.
