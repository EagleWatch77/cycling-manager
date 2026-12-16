-- =====================================================================================================================================================
-- CYCLING MANAGER – PRODUKČNÁ DIAGNOSTIKA (LEN ČÍTANIE)
-- =====================================================================================================================================================
-- Ako ju spustiť: Supabase → SQL Editor → New query → vlož CELÝ tento súbor → Run. Je to JEDEN príkaz SELECT, výsledkom je jedna tabuľka.
-- Stĺpec STATUS: OK = v poriadku / zhoda s očakávaním, WARN = treba posúdiť (napr. migrácia nie je nasadená, vypínač je zapnutý), FAIL = skutočný nesúlad
-- (napr. migrácia nasadená len čiastočne, chýba jadrová tabuľka, tabuľka bez RLS, skrytý stĺpec trhu čitateľný pre hráčov).
--
-- Čo skript NErobí: nič nezapisuje, nevytvára, nemaže, nespúšťa migrácie ani funkcie hry. Používa len SELECT nad katalógom (pg_class, pg_proc, information_schema)
-- a počty riadkov (count(*)) cez query_to_xml, ktorá sa pre neexistujúcu tabuľku ani nezavolá (chýbajúce objekty teda skript nezhodia).
-- Nezobrazuje žiadne osobné ani herné údaje manažérov: žiadne ID, e-maily, mená ani obsah riadkov, iba počty a nastavenia (vypínače, začiatok kalendára).
--
-- DÔKAZY O MIGRÁCIÁCH: každý riadok skupiny „migracie“ začína [POTVRDENÉ históriou migrácií] (Supabase má v supabase_migrations.schema_migrations presný záznam) alebo
-- [ODHAD z existujúcich objektov, nie história] (tabuľka s históriou neexistuje alebo záznam chýba). Pri ručnom spúšťaní v SQL Editore bude takmer vždy ODHAD.
-- DÔLEŽITÉ O VÝZNAME: „migrácia nájdená“ znamená, že objekty (tabuľky, funkcie, stĺpce, triggery), ktoré migrácia vytvára, v databáze existujú. Je to silný
-- dôkaz, no nie záznam o histórii spustenia. Ak Supabase vedie tabuľku supabase_migrations.schema_migrations, jej obsah sa ukáže zvlášť (riadky „history“).
-- Ak je migrácia za vypínačom, „nasadená“ ešte neznamená „zapnutá“: vypínače sú v skupine „flag“.
-- =====================================================================================================================================================
with
-- ---------------------------------------------------------------------------------------------------------------------------------------------------
-- 1) MIGRÁCIE a ich „odtlačky“ (objekty, ktoré migrácia vytvára). Formát: tbl:tabuľka  col:tabuľka.stĺpec  fn:funkcia  trg:trigger  priv-closed:tabuľka.stĺpec
-- ---------------------------------------------------------------------------------------------------------------------------------------------------
mig(ord, id, sigs) as (values
  ( 1, '20261114_01_tour_season_registrations', array['col:tour_registrations.season_id']),
  ( 2, '20261114_02_league_divisions',          array['tbl:league_divisions','tbl:league_memberships','tbl:league_rider_limits']),
  ( 3, '20261114_03_profiles_lockdown',         array['trg:profiles_league_guard']),
  ( 4, '20261115_01_training_security',         array['fn:save_my_training_plan','fn:training_plan_is_due','fn:season_week_at']),
  ( 5, '20261115_02_training_calendar_rules',   array['tbl:tour_schedule','fn:training_plannable_week','trg:tour_registrations_training_guard']),
  ( 6, '20261115_03_rider_development_tracking',array['tbl:rider_acquisitions','tbl:rider_attribute_history']),
  ( 7, '20261116_01_rider_contracts',           array['tbl:rider_contracts']),
  ( 8, '20261116_02_market_purchase_and_swap',  array['tbl:rider_swap_settings','tbl:rider_swaps','col:riders.on_market']),
  ( 9, '20261116_03_bike_frame_wheels',         array['col:bike_condition.frame','col:bike_condition.wheels']),
  (10, '20261116_04_league_standings',          array['tbl:league_points','tbl:league_ms_status','fn:league_standing_managers','col:profiles.country_code']),
  (11, '20261117_01_development_model_v2',      array['tbl:development_model_settings']),
  (12, '20261117_02_ovr_f4',                    array['fn:rider_overall_rating']),
  (13, '20261117_03_rider_state_model',         array['tbl:rider_state_settings']),
  (14, '20261117_04_training_plans_calendar',   array['tbl:game_calendar_settings','col:game_calendar_settings.calendar_v2_active']),
  (15, '20261119_01_market_hidden_columns_A',   array['fn:potential_to_stars','col:market_riders.potential_stars','fn:my_rider_estimates']),
  (16, '20261119_02_market_hidden_columns_B',   array['priv-closed:market_riders.potential','priv-closed:market_riders.trainability','priv-closed:market_riders.professionalism','priv-closed:market_riders.recovery']),
  (17, '20261119_04_dev_cap_s1_youth_floor_o5', array['fn:dev_phys_room','fn:apply_development_plan_v2']),
  (18, '20261119_06_market_rider_estimates',    array['tbl:private.market_estimate_secret','fn:market_rider_estimates']),
  (19, '20261122_01_sponsors_foundation',       array['tbl:sponsor_settings','tbl:sponsor_companies','tbl:sponsor_offers','tbl:sponsor_contracts','tbl:sponsor_payouts','fn:sponsor_week_key']),
  (20, '20261122_02_sponsor_catalog_main_30',   array['col:sponsor_companies.kind','col:sponsor_companies.catalog_no']),
  (21, '20261122_03_sponsor_offer_generator',   array['tbl:sponsor_generator_settings','tbl:sponsor_player_state','fn:sponsor_generate_offers_internal','fn:sponsor_weekly_update']),
  (22, '20261122_04_sponsor_generator_fixes',   array['fn:sponsor_player_lock','fn:sponsor_reachable_tours','fn:sponsor_duplicate_report']),
  (23, '20261122_05_sponsor_update_guards',     array['trg:sponsor_offers_company_guard_upd_trg','trg:sponsor_contracts_company_guard_upd_trg']),
  (24, '20261122_06_sponsor_secondary',         array['tbl:sponsor_generator_log','fn:sponsor_reachable_tours_min','col:sponsor_player_state.secondary_fill_week_key']),
  (25, '20261130_01_facility_scale_15',         array['tbl:facility_settings']),
  (26, '20261130_02_academy_foundation',        array['tbl:academy_settings','tbl:academy_riders','tbl:academy_offers','fn:academy_accept_offer']),
  (27, '20261130_03_academy_training',          array['tbl:academy_training_log','tbl:academy_training_progress','fn:academy_process_my_training']),
  (28, '20261130_04_academy_junior_races',      array['tbl:academy_tour_entries','tbl:academy_tour_stage_scores']),
  (29, '20261130_05_academy_departure',         array['fn:academy_depart_junior','fn:academy_set_successor']),
  (30, '20261201_06_academy_founding',          array['tbl:academy_manager_state','fn:academy_found','fn:academy_set_team','fn:academy_my_state']),
  (31, '20261202_07_staff_foundation',          array['tbl:staff_settings','tbl:staff_offers','tbl:staff_members','tbl:staff_events','fn:staff_my_state','fn:staff_hire','fn:staff_club_full_weeks']),
  (32, '20261202_08_staff_league_hook',         array['fn:staff_apply_league_change','trg:staff_profiles_league_after'])
),
sig as (
  select m.ord, m.id, s.sig,
    case split_part(s.sig, ':', 1)
      when 'tbl' then to_regclass(case when position('.' in split_part(s.sig, ':', 2)) > 0 then split_part(s.sig, ':', 2) else 'public.' || split_part(s.sig, ':', 2) end) is not null
      when 'fn'  then exists (select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname = 'public' and p.proname = split_part(s.sig, ':', 2))
      when 'col' then exists (select 1 from information_schema.columns c where c.table_schema = 'public'
                              and c.table_name = split_part(split_part(s.sig, ':', 2), '.', 1) and c.column_name = split_part(split_part(s.sig, ':', 2), '.', 2))
      when 'trg' then exists (select 1 from pg_trigger t where not t.tgisinternal and t.tgname = split_part(s.sig, ':', 2))
      -- skrytý stĺpec trhu je „zatvorený“, ak tabuľka+stĺpec existujú a role authenticated z neho nesmie čítať
      when 'priv-closed' then exists (select 1 from information_schema.columns c where c.table_schema = 'public'
                              and c.table_name = split_part(split_part(s.sig, ':', 2), '.', 1) and c.column_name = split_part(split_part(s.sig, ':', 2), '.', 2))
                              and exists (select 1 from pg_roles where rolname = 'authenticated')
                              and not has_column_privilege('authenticated', 'public.' || split_part(split_part(s.sig, ':', 2), '.', 1), split_part(split_part(s.sig, ':', 2), '.', 2), 'select')
    end as found
  from mig m cross join lateral unnest(m.sigs) as s(sig)
),
-- skutočná história: len ak Supabase vedie supabase_migrations.schema_migrations A obsahuje riadok s týmto presným názvom/verziou. Inak ide iba o ODHAD z objektov.
hist as (
  select to_regclass('supabase_migrations.schema_migrations') is not null as has_hist,
         coalesce((select count(*) from information_schema.columns k where k.table_schema = 'supabase_migrations' and k.table_name = 'schema_migrations' and k.column_name in ('version','name')), 0) as cols
),
migr as (
  select g.ord, g.id, g.total, g.hit, g.missing,
         case when h.has_hist and h.cols >= 1 then
           (xpath('/row/c/text()', query_to_xml(
              format('select count(*) as c from supabase_migrations.schema_migrations where version = %L %s', g.id,
                     case when exists (select 1 from information_schema.columns k where k.table_schema = 'supabase_migrations' and k.table_name = 'schema_migrations' and k.column_name = 'name')
                          then format('or name = %L', g.id) else '' end), false, true, '')))[1]::text::int > 0
         else false end as confirmed
  from (
    select ord, id, count(*) as total, count(*) filter (where found) as hit,
           string_agg(sig, ', ' order by sig) filter (where not found) as missing
    from sig group by ord, id
  ) g cross join hist h
),
-- ---------------------------------------------------------------------------------------------------------------------------------------------------
-- 2) VYPÍNAČE (feature flagy). Formát: názov, tabuľka, stĺpec, očakávaná hodnota (štandardne VYP = false; generátor ponúk sponzorov je štandardne zapnutý)
-- ---------------------------------------------------------------------------------------------------------------------------------------------------
flags(ord, label, tbl, col, expected, note) as (values
  ( 1, 'Akadémia',                         'academy_settings',           'enabled',             false, 'nezávislé od personálu'),
  ( 2, 'Personál',                         'staff_settings',             'enabled',             false, 'nezávislé od akadémie'),
  ( 3, 'Sponzori – ekonomika (peniaze)',   'sponsor_settings',           'economy_enabled',     false, 'podpis/výplaty zatiaľ neexistujú'),
  ( 4, 'Sponzori – generátor ponúk',       'sponsor_generator_settings', 'generator_enabled',   true,  'štandardne zapnutý (pauza je vypínač)'),
  ( 5, 'Zázemie – vylepšovanie',           'facility_settings',          'upgrades_enabled',    false, 'čaká na ekonomiku'),
  ( 6, 'Tréning V2 – model rozvoja',       'development_model_settings', 'enabled',             true,  'V PRODUKCII ZÁMERNE ZAPNUTÉ (majiteľ 2026-12-16)'),
  ( 7, 'Stav jazdca (únava, forma)',       'rider_state_settings',       'enabled',             true,  'V PRODUKCII ZÁMERNE ZAPNUTÉ (majiteľ 2026-12-16)'),
  ( 8, 'Kalendár V2 aktívny',              'game_calendar_settings',     'calendar_v2_active',  true,  'V PRODUKCII ZÁMERNE ZAPNUTÉ (majiteľ 2026-12-16); párne týždne preteky, nepárne tréning'),
  ( 9, 'Nákup z trhu a výmena jazdcov',    'rider_swap_settings',        'enabled',             false, 'kontrakty V1 sa viažu na nákup')
),
flagv as (
  select f.ord, f.label, f.tbl, f.col, f.expected, f.note,
    exists (select 1 from information_schema.columns c where c.table_schema = 'public' and c.table_name = f.tbl and c.column_name = f.col) as has_col,
    case when exists (select 1 from information_schema.columns c where c.table_schema = 'public' and c.table_name = f.tbl and c.column_name = f.col)
         then (xpath('/row/c/text()', query_to_xml(format('select %I::text as c from public.%I limit 1', f.col, f.tbl), false, true, '')))[1]::text
    end as val
  from flags f
),
-- ---------------------------------------------------------------------------------------------------------------------------------------------------
-- 3) POČTY RIADKOV. Formát: oblasť, popis, tabuľka, voliteľný WHERE (stĺpce musia existovať), pravidlo: info | zero | eq:N | min:N
-- ---------------------------------------------------------------------------------------------------------------------------------------------------
cnt(ord, area, label, tbl, cols, whr, rule) as (values
  ( 1, 'akademia',  'akadémie založené (manažéri so stavom)',     'academy_manager_state',    array[]::text[],        'true',                          'info'),
  ( 2, 'akademia',  'juniori v akadémii (všetci)',                'academy_riders',           array[]::text[],        'true',                          'info'),
  ( 3, 'akademia',  'ponuky talentov',                            'academy_offers',           array[]::text[],        'true',                          'info'),
  ( 4, 'akademia',  'záznamy tréningu juniorov',                  'academy_training_log',     array[]::text[],        'true',                          'info'),
  ( 5, 'akademia',  'štarty juniorov v Touroch',                  'academy_tour_entries',     array[]::text[],        'true',                          'info'),
  ( 6, 'akademia',  'skóre etáp juniorov',                        'academy_tour_stage_scores',array[]::text[],        'true',                          'info'),
  ( 7, 'personal',  'zamestnanci (aktívni)',                      'staff_members',            array['ended_at'],      'ended_at is null',              'info'),
  ( 8, 'personal',  'zamestnanci (ukončená kariéra)',             'staff_members',            array['ended_at'],      'ended_at is not null',          'info'),
  ( 9, 'personal',  'ponuky personálu',                           'staff_offers',             array[]::text[],        'true',                          'info'),
  (10, 'personal',  'udalosti personálu',                         'staff_events',             array[]::text[],        'true',                          'info'),
  (11, 'sponzori',  'hlavní sponzori (katalóg, aktívni; očakávané 30)',    'sponsor_companies', array['kind','active'], $$kind = 'main' and active$$,      'eq:30'),
  (12, 'sponzori',  'vedľajší sponzori (katalóg, aktívni; očakávané 50)',  'sponsor_companies', array['kind','active'], $$kind = 'secondary' and active$$, 'eq:50'),
  (13, 'sponzori',  'ponuky hlavných sponzorov (všetky)',         'sponsor_offers',           array['kind'],          $$kind = 'main'$$,               'info'),
  (14, 'sponzori',  'ponuky vedľajších sponzorov (všetky)',       'sponsor_offers',           array['kind'],          $$kind = 'secondary'$$,          'info'),
  (15, 'sponzori',  'otvorené ponuky',                            'sponsor_offers',           array['status'],        $$status = 'open'$$,             'info'),
  (16, 'sponzori',  'podpísané kontrakty (aktívne)',              'sponsor_contracts',        array['status'],        $$status = 'active'$$,           'zero'),
  (17, 'sponzori',  'výplaty sponzorov (očakávané 0, ekonomika VYP)','sponsor_payouts',       array[]::text[],        'true',                          'zero'),
  (18, 'sponzori',  'hráči so stavom generátora',                 'sponsor_player_state',     array[]::text[],        'true',                          'info'),
  (19, 'kontrakty', 'kontrakty jazdcov (všetky)',                 'rider_contracts',          array[]::text[],        'true',                          'info'),
  (20, 'kontrakty', 'kontrakty jazdcov (aktívne)',                'rider_contracts',          array['status'],        $$status = 'active'$$,           'info'),
  (21, 'kontrakty', 'nákupy jazdcov (rider_acquisitions)',        'rider_acquisitions',       array[]::text[],        'true',                          'info'),
  (22, 'kontrakty', 'výmeny jazdcov (rider_swaps)',               'rider_swaps',              array[]::text[],        'true',                          'info'),
  (23, 'trening',   'tréningové plány (training_plans)',          'training_plans',           array[]::text[],        'true',                          'info'),
  (24, 'trening',   'riadky kalendára Tourov (tour_schedule)',    'tour_schedule',            array[]::text[],        'true',                          'info'),
  (25, 'trh',       'jazdci na trhu (všetci)',                    'market_riders',            array[]::text[],        'true',                          'info'),
  (26, 'trh',       'jazdci na trhu (dostupní)',                  'market_riders',            array['status'],        $$status = 'available'$$,        'info'),
  (27, 'trh',       'jazdci na trhu zo štartovacej várky (generator_version začína „initial“)', 'market_riders', array['generator_version'], $$generator_version like 'initial%'$$, 'info'),
  (28, 'preteky',   'výsledky pretekov (race_results; očakávané 0, nič ich nezapisuje)', 'race_results', array[]::text[],        'true',                          'zero'),
  (29, 'ligy',      'podligy (league_divisions)',                 'league_divisions',         array[]::text[],        'true',                          'info'),
  (30, 'ligy',      'členstvá v ligách',                          'league_memberships',       array[]::text[],        'true',                          'info'),
  (31, 'ligy',      'body v ligových tabuľkách (league_points)',  'league_points',            array[]::text[],        'true',                          'info')
),
cntv as (
  select c.*,
    to_regclass('public.' || c.tbl) is not null as has_tbl,
    (to_regclass('public.' || c.tbl) is not null
     and (select count(*) from information_schema.columns k where k.table_schema = 'public' and k.table_name = c.tbl and k.column_name = any (c.cols)) = coalesce(array_length(c.cols, 1), 0)) as ok_cols,
    case when to_regclass('public.' || c.tbl) is not null
          and (select count(*) from information_schema.columns k where k.table_schema = 'public' and k.table_name = c.tbl and k.column_name = any (c.cols)) = coalesce(array_length(c.cols, 1), 0)
         then (xpath('/row/c/text()', query_to_xml(format('select count(*) as c from public.%I where %s', c.tbl, c.whr), false, true, '')))[1]::text::bigint
    end as n
  from cnt c
),
-- ---------------------------------------------------------------------------------------------------------------------------------------------------
-- 4) KALENDÁR
-- ---------------------------------------------------------------------------------------------------------------------------------------------------
cal as (
  select
    exists (select 1 from information_schema.columns c where c.table_schema = 'public' and c.table_name = 'game_calendar_settings' and c.column_name = 'season_one_start') as has_start,
    case when exists (select 1 from information_schema.columns c where c.table_schema = 'public' and c.table_name = 'game_calendar_settings' and c.column_name = 'season_one_start')
         then (xpath('/row/c/text()', query_to_xml('select season_one_start::text as c from public.game_calendar_settings limit 1', false, true, '')))[1]::text
    end as season_one_start
),
-- ---------------------------------------------------------------------------------------------------------------------------------------------------
-- 5) ZHODA SCHÉMY: jadrové tabuľky z supabase/schema.sql musia existovať; tabuľky bez zapnutého RLS sú riziko
-- ---------------------------------------------------------------------------------------------------------------------------------------------------
core(tbl) as (values
  ('admin_users'),('bike_condition'),('market_riders'),('player_facilities'),('premium_entitlements'),('profiles'),('race_results'),('riders'),('tour_registrations'),('training_plans')
),
-- tabuľky, ktoré kód pozná (schema.sql / migrácie), ale nie sú v zozname odtlačkov
known_extra(tbl) as (values
  ('rider_career_events'),('rider_load_events'),('rider_training_progress'),('rider_weekly_state'),('facility_scale_migration'),('season_transition_processing')
),
rls_off as (
  select string_agg(c.relname, ', ' order by c.relname) as names, count(*) as n
  from pg_class c join pg_namespace n on n.oid = c.relnamespace
  where n.nspname = 'public' and c.relkind = 'r' and not c.relrowsecurity
),
known_mig_tbl as (
  select distinct split_part(split_part(s.sig, ':', 2), '.', 1) as t
  from mig m cross join lateral unnest(m.sigs) as s(sig) where split_part(s.sig, ':', 1) = 'tbl'
),
unknown_tbl as (
  select string_agg(c.relname, ', ' order by c.relname) as names, count(*) as n
  from pg_class c join pg_namespace n on n.oid = c.relnamespace
  where n.nspname = 'public' and c.relkind = 'r'
    and c.relname not in (select tbl from core) and c.relname not in (select tbl from known_extra) and c.relname not in (select t from known_mig_tbl)
    and c.relname not like 'academy\_%' and c.relname not like 'staff\_%' and c.relname not like 'sponsor\_%'
),
-- ---------------------------------------------------------------------------------------------------------------------------------------------------
-- 6) VÝSLEDKY (grp = poradie skupiny, ord = poradie v skupine)
-- ---------------------------------------------------------------------------------------------------------------------------------------------------
r(grp, ord, area, chk, status, detail) as (
  -- prostredie
  select 1, 1, 'prostredie', 'databáza a čas servera', 'OK',
         'PostgreSQL ' || current_setting('server_version') || '; čas servera ' || to_char(now() at time zone 'Europe/Bratislava', 'YYYY-MM-DD HH24:MI') || ' (Europe/Bratislava)'
  union all
  select 1, 2, 'prostredie', 'História migrácií Supabase (supabase_migrations.schema_migrations)',
         case when to_regclass('supabase_migrations.schema_migrations') is null then 'WARN' else 'OK' end,
         case when to_regclass('supabase_migrations.schema_migrations') is null
              then 'tabuľka neexistuje (migrácie sa spúšťali ručne v SQL Editore): použi „odtlačky objektov“ nižšie'
              else 'záznamov: ' || (xpath('/row/c/text()', query_to_xml('select count(*) as c from supabase_migrations.schema_migrations', false, true, '')))[1]::text
                   || '; posledná verzia: ' || coalesce((xpath('/row/c/text()', query_to_xml('select max(version)::text as c from supabase_migrations.schema_migrations', false, true, '')))[1]::text, '-')
         end
  union all
  -- migrácie
  select 2, ord, 'migracie', id,
         case when hit = total then 'OK' when hit = 0 then 'WARN' else 'FAIL' end,
         case when confirmed then '[POTVRDENÉ históriou migrácií] ' else '[ODHAD z existujúcich objektov, nie história] ' end ||
         case when hit = total then 'objekty nájdené (' || hit || '/' || total || ')'
              when hit = 0 then 'nenájdená (žiadny z ' || total || ' objektov) – v poriadku, ak ešte nebola nasadená'
              else 'ČIASTOČNE nasadená (' || hit || '/' || total || '), chýba: ' || missing end
  from migr
  union all
  select 2, 100, 'migracie', 'súhrn dôkazov o migráciách', 'OK',
         count(*) filter (where confirmed) || ' potvrdených históriou, ' || count(*) filter (where not confirmed and hit = total) || ' len odhad z objektov (kompletné), '
         || count(*) filter (where hit > 0 and hit < total) || ' čiastočné, ' || count(*) filter (where hit = 0) || ' nenájdené (z ' || count(*) || ')'
  from migr
  union all
  -- vypínače
  select 3, ord, 'flag', label,
         case when not has_col then 'WARN' when val is null then 'WARN' when val = expected::text then 'OK' else 'WARN' end,
         case when not has_col then 'tabuľka alebo stĺpec ' || tbl || '.' || col || ' neexistuje (migrácia nenasadená)'
              when val is null then tbl || '.' || col || ': tabuľka je prázdna (chýba jednoriadkové nastavenie)'
              when val = expected::text then col || ' = ' || val || ' (podľa očakávania' || case when note <> '' then '; ' || note else '' end || ')'
              else col || ' = ' || val || ' (očakávané ' || expected::text || ') – skontroluj, či je to zámerné' end
  from flagv
  union all
  -- kalendár
  select 4, 1, 'kalendar', 'začiatok prvej sezóny (game_calendar_settings.season_one_start)',
         case when not has_start then 'WARN' when season_one_start = '2026-08-17' then 'OK' else 'FAIL' end,
         case when not has_start then 'tabuľka chýba (migrácia 20261117_04 nenasadená); aplikácia použije vstavaný dátum 2026-08-17'
              when season_one_start = '2026-08-17' then season_one_start || ' (zhoda s aplikáciou, pondelok)'
              else season_one_start || ' ≠ 2026-08-17 v kóde aplikácie (SEASON_ONE_START): kalendár v DB a v aplikácii sa rozchádzajú' end
  from cal
  union all
  select 4, 2, 'kalendar', 'aktuálny herný týždeň a sezóna (výpočet z uloženého začiatku)',
         case when has_start then 'OK' else 'WARN' end,
         case when has_start then 'týždeň ' || ((current_date - season_one_start::date) / 7 + 1) || ', sezóna ' || (((current_date - season_one_start::date) / 7) / 10 + 1)
                                  || ', týždeň v sezóne ' || ((((current_date - season_one_start::date) / 7) % 10) + 1)
              else 'nedá sa vypočítať (chýba nastavenie)' end
  from cal
  union all
  select 4, 3, 'kalendar', 'verzia kalendára (calendar_v2_active)',
         case when exists (select 1 from flagv where label = 'Kalendár V2 aktívny' and has_col) then 'OK' else 'WARN' end,
         coalesce((select 'calendar_v2_active = ' || coalesce(val, 'NULL') from flagv where label = 'Kalendár V2 aktívny' and has_col), 'stĺpec chýba: platí starší kalendár bez V2')
  union all
  -- počty
  select 5, ord, area, label,
         case when not (has_tbl and ok_cols) then 'WARN'
              when rule = 'info' then 'OK'
              when rule = 'zero' then case when n = 0 then 'OK' else 'WARN' end
              when rule like 'eq:%' then case when n = split_part(rule, ':', 2)::bigint then 'OK' else 'WARN' end
              when rule like 'min:%' then case when n >= split_part(rule, ':', 2)::bigint then 'OK' else 'WARN' end
         end,
         case when not has_tbl then 'tabuľka ' || tbl || ' neexistuje (migrácia nenasadená)'
              when not ok_cols then 'tabuľka ' || tbl || ' existuje, ale chýba potrebný stĺpec (' || array_to_string(cols, ', ') || ')'
              else n::text || case when rule = 'zero' and n > 0 then ' (očakávané 0)'
                                   when rule like 'eq:%' and n <> split_part(rule, ':', 2)::bigint then ' (očakávané ' || split_part(rule, ':', 2) || ')' else '' end end
  from cntv
  union all
  select 5, 40, 'personal', 'vek klubov: najstarší klub a počet klubov registrovaných pred začiatkom kalendára',
         case when not (to_regclass('public.profiles') is not null and exists (select 1 from information_schema.columns k where k.table_schema='public' and k.table_name='profiles' and k.column_name='created_at')) then 'WARN'
              else 'OK' end,
         case when not (to_regclass('public.profiles') is not null and exists (select 1 from information_schema.columns k where k.table_schema='public' and k.table_name='profiles' and k.column_name='created_at'))
              then 'profiles.created_at neexistuje: vek klubu sa nedá určiť'
              else 'najstarší účet: ' || coalesce((xpath('/row/c/text()', query_to_xml('select min(created_at)::date::text as c from public.profiles', false, true, '')))[1]::text, '-')
                   || '; účtov spolu: ' || (xpath('/row/c/text()', query_to_xml('select count(*) as c from public.profiles', false, true, '')))[1]::text
                   || '; z toho registrovaných pred 2026-08-17 (vek klubu sa im počíta zo skutočnej registrácie): '
                   || (xpath('/row/c/text()', query_to_xml($q$select count(*) as c from public.profiles where created_at < timestamptz '2026-08-17 00:00:00+00'$q$, false, true, '')))[1]::text
         end
  union all
  select 5, 41, 'personal', 'vek klubov: účty bez dôveryhodného dátumu registrácie (created_at v budúcnosti)',
         case when not (to_regclass('public.profiles') is not null and exists (select 1 from information_schema.columns k where k.table_schema='public' and k.table_name='profiles' and k.column_name='created_at')) then 'WARN'
              when (xpath('/row/c/text()', query_to_xml('select count(*) as c from public.profiles where created_at > now() + interval ''1 day''', false, true, '')))[1]::text::int > 0 then 'FAIL'
              else 'OK' end,
         case when not (to_regclass('public.profiles') is not null and exists (select 1 from information_schema.columns k where k.table_schema='public' and k.table_name='profiles' and k.column_name='created_at'))
              then 'nedá sa overiť'
              else (xpath('/row/c/text()', query_to_xml('select count(*) as c from public.profiles where created_at > now() + interval ''1 day''', false, true, '')))[1]::text || ' účtov s dátumom registrácie v budúcnosti (očakávané 0)' end
  union all
  -- bezpečnosť a skryté hodnoty trhu
  select 6, 1, 'trh', 'skryté stĺpce trhu nie sú čitateľné pre hráčov (rola authenticated)',
         case when to_regclass('public.market_riders') is null then 'WARN'
              when exists (select 1 from information_schema.columns c where c.table_schema = 'public' and c.table_name = 'market_riders' and c.column_name = 'potential'
                           and has_column_privilege('authenticated', 'public.market_riders', 'potential', 'select')) then 'FAIL'
              else 'OK' end,
         case when to_regclass('public.market_riders') is null then 'tabuľka market_riders neexistuje'
              when exists (select 1 from information_schema.columns c where c.table_schema = 'public' and c.table_name = 'market_riders' and c.column_name = 'potential'
                           and has_column_privilege('authenticated', 'public.market_riders', 'potential', 'select'))
              then 'stĺpec potential je čitateľný pre hráčov (migrácia B nebola použitá alebo bola vrátená): skryté hodnoty unikajú'
              else 'potential je zatvorený (migrácia B použitá)' end
  union all
  select 6, 2, 'personal', 'bonusy personálu nie sú dostupné klientovi (staff_bonus)',
         case when to_regprocedure('public.staff_bonus(uuid,text,timestamptz)') is null then 'WARN'
              when has_function_privilege('authenticated', 'public.staff_bonus(uuid,text,timestamptz)', 'execute') then 'FAIL' else 'OK' end,
         case when to_regprocedure('public.staff_bonus(uuid,text,timestamptz)') is null then 'funkcia neexistuje (personál nenasadený)'
              when has_function_privilege('authenticated', 'public.staff_bonus(uuid,text,timestamptz)', 'execute') then 'funkciu môže volať hráč, má byť len serverová'
              else 'iba serverová (podľa návrhu)' end
  union all
  -- zhoda schémy
  select 7, 1, 'schema', 'jadrové tabuľky (schema.sql) existujú',
         case when (select count(*) from core where to_regclass('public.' || tbl) is null) = 0 then 'OK' else 'FAIL' end,
         case when (select count(*) from core where to_regclass('public.' || tbl) is null) = 0 then 'všetkých ' || (select count(*) from core)::text || ' nájdených'
              else 'chýba: ' || (select string_agg(tbl, ', ' order by tbl) from core where to_regclass('public.' || tbl) is null) end
  union all
  select 7, 2, 'schema', 'všetky tabuľky v schéme public majú zapnuté RLS',
         case when n = 0 then 'OK' else 'FAIL' end,
         case when n = 0 then 'áno' else 'bez RLS (' || n || '): ' || names end
  from rls_off
  union all
  select 7, 3, 'schema', 'tabuľky v public, ktoré nepozná kód ani migrácie',
         case when n = 0 then 'OK' else 'WARN' end,
         case when n = 0 then 'žiadne' else n || ': ' || names || ' (môžu byť zámerné alebo zvyšky po starých pokusoch)' end
  from unknown_tbl
)
-- ---------------------------------------------------------------------------------------------------------------------------------------------------
-- VÝSLEDOK: najprv súhrn, potom jednotlivé kontroly podľa skupín
-- ---------------------------------------------------------------------------------------------------------------------------------------------------
select * from (
  select 0 as grp, 0 as ord, 'SÚHRN' as area, 'počet kontrol OK / WARN / FAIL' as chk,
         case when count(*) filter (where status = 'FAIL') > 0 then 'FAIL' when count(*) filter (where status = 'WARN') > 0 then 'WARN' else 'OK' end as status,
         count(*) filter (where status = 'OK') || ' OK, ' || count(*) filter (where status = 'WARN') || ' WARN, ' || count(*) filter (where status = 'FAIL') || ' FAIL (z ' || count(*) || ')' as detail
  from r
  union all
  select grp, ord, area, chk, status, detail from r
) x
order by grp, ord;
