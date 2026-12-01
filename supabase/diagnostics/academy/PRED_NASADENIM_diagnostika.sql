-- ============================================================================
-- Diagnostika PRED nasadením akadémie (READ-ONLY). Nič nemení, nič nevytvára; beží v transakcii "read only".
-- Spustenie: Supabase → SQL Editor → New query → vlož celý súbor → Run. Výsledok je JEDNA tabuľka (area, check, status, detail).
-- status: OK = v poriadku | INFO = len informácia | WARN = pozri detail, nasadzovanie to nemusí blokovať | FAIL = migrácia by zlyhala alebo by bola nesprávna – NENASADZUJ a pošli mi tabuľku.
-- Súbor nepotrebuje žiadne heslo ani prepojenie; výsledky nezdieľaj, ak obsahujú niečo, čo nechceš (obsahuje len počty a názvy objektov).
-- ============================================================================
begin read only;

with
cnt as (   -- helper: safe count of rows of an existing table (NULL when the table does not exist)
  select t as tbl, case when to_regclass('public.' || t) is null then null
    else (xpath('/row/c/text()', query_to_xml(format('select count(*) c from public.%I', t), false, true, '')))[1]::text::bigint end as n
  from unnest(array['profiles','riders','player_facilities','market_riders','training_plans','tour_registrations','tour_schedule','season_transition_processing',
                    'game_calendar_settings','admin_users','rider_training_progress','development_model_settings']) t
),
need_fn(sig, why) as (values
  ('public.upgrade_facility(text)', 'zázemie'), ('public.apply_development_plan_v2(uuid)', 'tréning V2 (patch v migrácii 01)'), ('public.apply_training_plan_internal(uuid)', 'tréning V1 (patch v migrácii 01)'),
  ('public.process_season_aging()', 'prechod sezóny'), ('public.game_week_index(timestamptz)', 'herný týždeň'), ('public.game_season_one_start()', 'začiatok sezóny 1'),
  ('public.season_id_at(timestamptz)', 'sezóna'), ('public.season_week_at(timestamptz)', 'týždeň sezóny'), ('public.season_number_of(text)', 'číslo sezóny'),
  ('public.sponsor_week_key(timestamptz)', 'týždenný kľúč (nedeľa Bratislava)'), ('public.rider_overall_rating(jsonb)', 'OVR (F4)'), ('public.potential_to_stars(integer)', 'hviezdy potenciálu'),
  ('public.dev_efficiency(numeric,boolean)', 'V2 pomocná'), ('public.dev_plan_phys(integer)', 'V2 pomocná'), ('public.dev_plan_tech(integer)', 'V2 pomocná'),
  ('public.dev_shape_plan(text)', 'V2 pomocná'), ('public.dev_attribute_gap(text,text)', 'V2 pomocná'), ('public.dev_phys_room(double precision,double precision,integer)', 'V2 pomocná (S1/O5)'),
  ('public.game_calendar_info()', 'kalendár V2'), ('public.game_calendar_v2_active()', 'kalendár V2'), ('public.development_model_enabled()', 'prepínač V2'),
  ('public.activate_game_calendar_v2(boolean)', 'aktivácia kalendára V2')
),
patch(sig, txt) as (values   -- texts that migration 01 replaces (each must occur exactly once, unless the function is already patched)
  ('public.apply_development_plan_v2(uuid)', 'v_league_cap := case coalesce(v_league, ''rookie'') when ''rookie'' then 1 when ''amateur'' then 2 when ''continental'' then 3 when ''pro'' then 4 when ''elite'' then 5 else 1 end;'),
  ('public.apply_development_plan_v2(uuid)', 'if v_is_admin then v_league_cap := 5; end if;'),
  ('public.apply_development_plan_v2(uuid)', 'v_team_cap := least(5, v_tcl + 1);'),
  ('public.apply_development_plan_v2(uuid)', 'v_etl := least(v_tl, v_cap); v_erl := least(v_rl, v_cap);'),
  ('public.apply_training_plan_internal(uuid)', E'v_league_cap := case v_league\n    when ''rookie'' then 1\n    when ''amateur'' then 2\n    when ''continental'' then 3\n    when ''pro'' then 4\n    when ''elite'' then 5\n    else 1\n  end;'),
  ('public.apply_training_plan_internal(uuid)', E'if v_is_admin then\n    v_league_cap := 5;\n  end if;'),
  ('public.apply_training_plan_internal(uuid)', 'v_team_center_cap := least(5, v_team_center_level + 1);'),
  ('public.apply_training_plan_internal(uuid)', 'v_effective_training_level := least(v_training_level, v_training_cap);'),
  ('public.apply_training_plan_internal(uuid)', 'v_effective_recovery_level := least(v_recovery_level, v_training_cap);')
),
defs as (select p.sig, case when to_regprocedure(p.sig) is null then null else pg_get_functiondef(to_regprocedure(p.sig)) end as def from (select distinct sig from patch) p),
fac as (   -- facility levels (only when the table exists)
  select case when to_regclass('public.player_facilities') is null then null else
    (xpath('/row/c/text()', query_to_xml($q$
      select coalesce(string_agg(f || ': ' || lv, ' | ' order by f), '(žiadne riadky)') c from (
        select f, string_agg(l || '×' || n, ', ' order by l) lv from (
          select 'training' f, training_level l, count(*) n from public.player_facilities group by 2
          union all select 'recovery', recovery_level, count(*) from public.player_facilities group by 2
          union all select 'scouting', scouting_level, count(*) from public.player_facilities group by 2
          union all select 'technical', technical_level, count(*) from public.player_facilities group by 2
          union all select 'team_center', team_center_level, count(*) from public.player_facilities group by 2) x group by f) y$q$, false, true, '')))[1]::text end as dist,
  case when to_regclass('public.player_facilities') is null then null else
    (xpath('/row/c/text()', query_to_xml($q$select count(*) c from public.player_facilities where greatest(training_level, recovery_level, scouting_level, technical_level, team_center_level) > 5$q$, false, true, '')))[1]::text::int end as above5,
  case when to_regclass('public.player_facilities') is null then null else
    (xpath('/row/c/text()', query_to_xml($q$select count(*) c from public.player_facilities where least(training_level, recovery_level, scouting_level, technical_level, team_center_level) < 1$q$, false, true, '')))[1]::text::int end as below1
),
cal as (select case when to_regprocedure('public.game_calendar_info()') is null then null else
    (xpath('/row/c/text()', query_to_xml('select public.game_calendar_info()::text c', false, true, '')))[1]::text end as info),
res(area, chk, status, detail, ord) as (
  -- A. server
  select 'server', 'verzia PostgreSQL', case when current_setting('server_version_num')::int >= 130000 then 'OK' else 'FAIL' end, current_setting('server_version'), 10
  union all select 'server', 'role anon a authenticated', case when (select count(*) from pg_roles where rolname in ('anon','authenticated')) = 2 then 'OK' else 'FAIL' end, 'nájdené roly: ' || (select count(*) from pg_roles where rolname in ('anon','authenticated')), 11
  -- B. tables
  union all select 'tabuľky', 'tabuľka ' || tbl, case when n is null then 'FAIL' else 'OK' end, coalesce(n::text || ' riadkov', 'CHÝBA'), 20 from cnt
  -- C. functions
  union all select 'funkcie', sig, case when to_regprocedure(sig) is null then 'FAIL' else 'OK' end, case when to_regprocedure(sig) is null then 'CHÝBA – ' else '' end || why, 30 from need_fn
  -- D. patch targets of migration 01
  union all select 'patch 01', d.sig, case when d.def is null then 'FAIL'
      when position('facility_effect_level' in d.def) > 0 then 'OK' else
        case when (select bool_and((length(d.def) - length(replace(d.def, p.txt, ''))) = length(p.txt)) from patch p where p.sig = d.sig) then 'OK' else 'FAIL' end end,
    case when d.def is null then 'funkcia chýba'
      when position('facility_effect_level' in d.def) > 0 then 'už opravená migráciou 01 (opakované spustenie je v poriadku)'
      else 'pôvodný text nájdený presne raz pre každý patch: ' ||
        (select count(*) filter (where (length(d.def) - length(replace(d.def, p.txt, ''))) = length(p.txt)) || ' z ' || count(*) from patch p where p.sig = d.sig) end, 40
  from defs d
  -- E. what is already applied
  union all select 'stav', 'migrácia 01 (zázemie 1–15)', 'INFO', case when to_regclass('public.facility_scale_migration') is null then 'ešte nespustená' else 'UŽ SPUSTENÁ' end, 50
  union all select 'stav', 'migrácia 02 (základ akadémie)', 'INFO', case when to_regclass('public.academy_config') is null then 'ešte nespustená' else 'UŽ SPUSTENÁ' end, 51
  union all select 'stav', 'migrácia 03 (tréning akadémie)', 'INFO', case when to_regclass('public.academy_training_log') is null then 'ešte nespustená' else 'UŽ SPUSTENÁ' end, 52
  union all select 'stav', 'migrácia 04 (juniorské preteky)', 'INFO', case when to_regclass('public.academy_tour_entries') is null then 'ešte nespustená' else 'UŽ SPUSTENÁ' end, 53
  union all select 'stav', 'migrácia 05 (odchod a nástupca)', 'INFO', case when to_regprocedure('public.academy_set_successor(uuid)') is null then 'ešte nespustená' else 'UŽ SPUSTENÁ' end, 56
  -- E2. prerequisites of stage 5 (races) and stage 6 (departure)
  union all select 'preteky', 'tour_registrations: jednostĺpcový unique/PK index na id (cudzí kľúč migrácie 04)',
    case when to_regclass('public.tour_registrations') is null then 'FAIL' when exists (select 1 from pg_index i join pg_attribute a on a.attrelid = i.indrelid and a.attnum = any(i.indkey)
        where i.indrelid = to_regclass('public.tour_registrations') and i.indisunique and i.indnatts = 1 and a.attname = 'id') then 'OK' else 'FAIL' end, 'migrácia 04 odkazuje na tour_registrations(id)', 110
  union all select 'preteky', 'tour_registrations.registered_at, rider_id, tour_id, season_id',
    case when (select count(*) from information_schema.columns where table_schema = 'public' and table_name = 'tour_registrations' and column_name in ('registered_at','rider_id','tour_id','season_id')) = 4 then 'OK' else 'FAIL' end, 'snímka juniorov sa robí pri vložení registrácie', 111
  union all select 'preteky', 'riders.player_id (hlavný jazdec patrí manažérovi)', case when exists (select 1 from information_schema.columns where table_schema = 'public' and table_name = 'riders' and column_name = 'player_id') then 'OK' else 'FAIL' end, '', 112
  union all select 'preteky', 'tour_schedule: každá Tour najviac raz a známa (profil etáp je v konfigurácii pre 5 Tour)',
    case when to_regclass('public.tour_schedule') is null then 'FAIL'
         when (xpath('/row/c/text()', query_to_xml('select count(*) c from (select tour_id from public.tour_schedule group by 1 having count(*) > 1) x', false, true, '')))[1]::text::int > 0 then 'FAIL'
         when (xpath('/row/c/text()', query_to_xml('select count(*) c from public.tour_schedule where tour_id not in (''danube-tour'',''coastal-tour'',''highlands-tour'',''northern-crown-tour'',''silver-horizon-tour'')', false, true, '')))[1]::text::int > 0 then 'WARN' else 'OK' end,
    case when to_regclass('public.tour_schedule') is null then 'tabuľka chýba' else 'tour_id: ' || coalesce((xpath('/row/c/text()', query_to_xml('select string_agg(tour_id || ''@'' || week_number, '', '' order by week_number) c from public.tour_schedule', false, true, '')))[1]::text, '(žiadne)') end, 113
  union all select 'preteky', 'existujúce triggery na tour_registrations (migrácia 04 pridá dva vlastné)', 'INFO',
    case when to_regclass('public.tour_registrations') is null then '?' else coalesce((select string_agg(tgname, ', ' order by tgname) from pg_trigger where tgrelid = to_regclass('public.tour_registrations') and not tgisinternal), '(žiadne)') end, 114
  union all select 'preteky', 'existujúce registrácie na Tour (pred migráciou 04 nemajú snímku juniorov; juniori ešte neexistujú)', 'INFO', coalesce((select n::text from cnt where tbl = 'tour_registrations'), '?'), 115
  union all select 'preteky', 'manažéri s viacerými jazdcami (snímka platí pre registráciu ktoréhokoľvek jazdca manažéra)', 'INFO',
    case when to_regclass('public.riders') is null then '?' else (xpath('/row/c/text()', query_to_xml('select count(*) c from (select player_id from public.riders group by 1 having count(*) > 1) x', false, true, '')))[1]::text end, 116
  union all select 'stav', 'migrácia 06 (založenie akadémie, prepínač tímov)', 'INFO', case when to_regclass('public.academy_manager_state') is null then 'ešte nespustená' else 'UŽ SPUSTENÁ' end, 57
  union all select 'stav', 'brána "akadémia založená" (migrácia 02/06)', 'INFO',
    case when to_regprocedure('public.academy_require_founded(uuid)') is null then 'neexistuje (vznikne v migrácii 02)'
         when position('academy_not_founded' in pg_get_functiondef(to_regprocedure('public.academy_require_founded(uuid)'))) > 0 then 'skutočná kontrola (migrácia 06)' else 'prázdny zástupca (migrácia 02)' end, 58
  union all select 'dáta', 'manažéri s existujúcimi dátami akadémie (migrácia 06 ich zapíše ako ZALOŽENÉ)', 'INFO',
    case when to_regclass('public.academy_riders') is null then 'tabuľky akadémie ešte neexistujú (0)' else
      (xpath('/row/c/text()', query_to_xml('select count(*) c from (select manager_id from public.academy_riders union select manager_id from public.academy_offers) x', false, true, '')))[1]::text end, 93
  union all select 'stav', 'hook process_manager_events_before_change', 'INFO',
    case when to_regprocedure('public.process_manager_events_before_change(uuid)') is null then 'neexistuje (vznikne v migrácii 01)'
         when position('academy_process_due' in pg_get_functiondef(to_regprocedure('public.process_manager_events_before_change(uuid)'))) > 0 then 'skutočný hook (migrácia 03)' else 'prázdny zástupca (migrácia 01)' end, 54
  union all select 'stav', 'objekty academy_* mimo migrácií', case when to_regclass('public.academy_config') is null and exists (select 1 from pg_class c join pg_namespace n on n.oid = c.relnamespace where n.nspname = 'public' and c.relname like 'academy\_%') then 'WARN' else 'OK' end,
    (select coalesce(string_agg(c.relname, ', '), 'žiadne') from pg_class c join pg_namespace n on n.oid = c.relnamespace where n.nspname = 'public' and c.relname like 'academy\_%'), 55
  -- F. facilities
  union all select 'zázemie', 'rozdelenie úrovní (budova: úroveň×počet)', 'INFO', coalesce((select dist from fac), 'tabuľka chýba'), 60
  union all select 'zázemie', 'riadky s úrovňou nad 5 pred migráciou 01', case when to_regclass('public.facility_scale_migration') is not null then 'INFO' when (select above5 from fac) > 0 then 'WARN' else 'OK' end,
    coalesce((select above5 from fac)::text, '?') || case when to_regclass('public.facility_scale_migration') is null then ' (pred migráciou má byť 0; po nej sú úrovne 1, 3, 6, 9, 12, 15)' else ' (migrácia už prebehla)' end, 61
  union all select 'zázemie', 'riadky s úrovňou pod 1', case when coalesce((select below1 from fac), 0) > 0 then 'FAIL' else 'OK' end, coalesce((select below1 from fac)::text, '?'), 62
  union all select 'zázemie', 'stĺpec academy_level', 'INFO', case when exists (select 1 from information_schema.columns where table_schema = 'public' and table_name = 'player_facilities' and column_name = 'academy_level') then 'existuje' else 'ešte neexistuje (vznikne v 01)' end, 63
  union all select 'zázemie', 'CHECK obmedzenia úrovní 1–5 (budú nahradené 1–15)', 'INFO',
    (select count(*) || ' obmedzení' from pg_constraint where conrelid = to_regclass('public.player_facilities') and contype = 'c' and pg_get_constraintdef(oid) ~ '_level <= 5\)'), 64
  union all select 'zázemie', 'hráči bez riadku zázemia (vznikne lazy, úroveň 1)', 'INFO',
    coalesce((select (cnt1.n - cnt2.n)::text from cnt cnt1, cnt cnt2 where cnt1.tbl = 'profiles' and cnt2.tbl = 'player_facilities'), '?'), 65
  -- G. calendar
  union all select 'kalendár', 'game_calendar_info()', 'INFO', coalesce((select info from cal), 'funkcia chýba'), 70
  union all select 'kalendár', 'Tour v týždňoch V2 (Highlands 2, Danube 4, Coastal 6, Northern Crown 8, Silver Horizon 10) – presné priradenie',
    case when (select info from cal) is null then 'FAIL'
         when (select count(*) from jsonb_each_text((select info from cal)::jsonb -> 'tours') t(k, v)
                where (k, v) in (('highlands-tour','2'),('danube-tour','4'),('coastal-tour','6'),('northern-crown-tour','8'),('silver-horizon-tour','10'))) = 5
              and (select count(*) from jsonb_each_text((select info from cal)::jsonb -> 'tours')) = 5 then 'OK'
         else 'WARN' end,
    case when (select info from cal) is null then 'funkcia game_calendar_info() chýba'
         else 'tour_schedule: ' || coalesce((select string_agg(k || '@' || v, ', ' order by v::int, k) from jsonb_each_text((select info from cal)::jsonb -> 'tours') t(k, v)), '(prázdna)')
              || case when (select count(*) from jsonb_each_text((select info from cal)::jsonb -> 'tours')) = 0 then '  → tabuľka je prázdna' else '' end end, 71
  union all select 'kalendár', 'príznak kalendára V2 (game_calendar_settings.calendar_v2_active)',
    case when (select info from cal) is null then 'FAIL'
         when ((select info from cal)::jsonb -> 'v2_active' = 'true'::jsonb) and (select count(*) from jsonb_each_text((select info from cal)::jsonb -> 'tours') t(k, v)
                where (k, v) in (('highlands-tour','2'),('danube-tour','4'),('coastal-tour','6'),('northern-crown-tour','8'),('silver-horizon-tour','10'))) = 5 then 'OK'
         when ((select info from cal)::jsonb -> 'v2_active' = 'true'::jsonb) then 'WARN'
         else 'WARN' end,
    case when (select info from cal) is null then 'chýba'
         else 'v2_active=' || ((select info from cal)::jsonb ->> 'v2_active') ||
           case when ((select info from cal)::jsonb -> 'v2_active' = 'true'::jsonb) and (select count(*) from jsonb_each_text((select info from cal)::jsonb -> 'tours') t(k, v)
                       where (k, v) in (('highlands-tour','2'),('danube-tour','4'),('coastal-tour','6'),('northern-crown-tour','8'),('silver-horizon-tour','10'))) <> 5
                then '  → NESÚLAD: príznak je zapnutý, ale týždne Tour nezodpovedajú V2'
                when (select info from cal)::jsonb -> 'v2_active' <> 'true'::jsonb
                then '  → kalendár V2 NIE JE aktívny. Juniorské preteky (etapa 5) čítajú týždne z tour_schedule; so starým kalendárom (Danube a Coastal v tom istom týždni 5) by akadémia nebola správna. Aktivácia je jeden vedomý krok mimo akadémie: najprv prečítaj riadok „konflikty kalendára V2“, potom select public.activate_game_calendar_v2();'
                else '' end end, 72
  union all select 'kalendár', 'konflikty kalendára V2 (len informácia, čo by aktivácia posunula; nič sa nemení)', 'INFO',
    case when to_regprocedure('public.calendar_v2_conflicts()') is null then 'funkcia ešte neexistuje'
         else (xpath('/row/c/text()', query_to_xml('select count(*) || '' riadkov (zoznam: select * from public.calendar_v2_conflicts();)'' c from public.calendar_v2_conflicts()', false, true, '')))[1]::text end, 73
  union all select 'kalendár', 'začiatok sezóny 1', 'INFO', coalesce((select (info::jsonb ->> 'season_one_start') from cal), '?') || '  (herný týždeň teraz: ' || coalesce(case when to_regprocedure('public.game_week_index(timestamptz)') is null then null else (xpath('/row/c/text()', query_to_xml('select public.game_week_index(now())::text c', false, true, '')))[1]::text end, '?') || ')', 72
  -- H. switches and data
  union all select 'prepínače', 'Development V2 zapnutý', 'INFO', coalesce(case when to_regprocedure('public.development_model_enabled()') is null then null else (xpath('/row/c/text()', query_to_xml('select public.development_model_enabled()::text c', false, true, '')))[1]::text end, '?'), 80
  union all select 'dáta', 'hráči podľa ligy', 'INFO', case when to_regclass('public.profiles') is null then '?' else
    (xpath('/row/c/text()', query_to_xml('select coalesce(string_agg(coalesce(league, ''NULL'') || ''×'' || n, '', '' order by league), ''(žiadne)'') c from (select league, count(*) n from public.profiles group by 1) x', false, true, '')))[1]::text end, 90
  union all select 'dáta', 'nespracované tréningové plány (applied_at is null)', 'INFO', case when to_regclass('public.training_plans') is null then '?' else
    (xpath('/row/c/text()', query_to_xml('select count(*) c from public.training_plans where applied_at is null', false, true, '')))[1]::text end, 91
  union all select 'dáta', 'registrácie na Tour (tour_registrations)', 'INFO', coalesce((select n::text from cnt where tbl = 'tour_registrations'), '?') || ' riadkov; stĺpce rider_id/tour_id/season_id: ' ||
    (select count(*) from information_schema.columns where table_schema = 'public' and table_name = 'tour_registrations' and column_name in ('rider_id','tour_id','season_id')) || ' z 3', 92
  union all select 'triggery', 'triggery na profiles', 'INFO', coalesce((select string_agg(tgname, ', ' order by tgname) from pg_trigger where tgrelid = to_regclass('public.profiles') and not tgisinternal), '(žiadne)'), 100
)
select area, chk as "check", status, detail from res order by case status when 'FAIL' then 0 when 'WARN' then 1 else 2 end, ord, chk;

rollback;
