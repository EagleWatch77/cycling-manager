-- ============================================================================
-- Diagnostika personálu (READ-ONLY). Nič nemení, nič nevytvára; beží v transakcii "read only". Bezpečné na ostrej aj testovacej databáze.
-- Spustenie: Supabase → SQL Editor → New query → vlož celý súbor → Run. Výsledok je JEDNA tabuľka (check, status, detail). Bez hesiel, len počty a názvy.
-- status: OK = v poriadku | INFO = len informácia | WARN = pozri detail | FAIL = nesprávny stav – NENASADZUJ / oprav a pošli mi tabuľku.
-- Funguje PRED migráciami 07 a 08 (ukáže, že chýbajú), aj PO nich.
-- ============================================================================
begin read only;

with
t(name) as (values ('staff_settings'), ('staff_config'), ('staff_offers'), ('staff_members'), ('staff_events')),
have as (select name, to_regclass('public.' || name) is not null as ok from t),
fn(sig) as (values ('public.staff_my_state()'), ('public.staff_hire(uuid,boolean)'), ('public.staff_dismiss(uuid)'), ('public.staff_ack_events()'), ('public.staff_apply_league_change(uuid,text,timestamptz)')),
fnhave as (select sig, to_regprocedure(sig) is not null as ok from fn),
mig as (select (select bool_and(ok) from have) and (select bool_and(ok) from fnhave) as ok),                 -- migrations 07 and 08 are in place
dep as (select to_regclass('public.academy_countries') is not null and to_regclass('public.academy_first_names') is not null and to_regclass('public.academy_surnames') is not null as names,
               to_regprocedure('public.process_manager_events_before_change(uuid)') is not null as hook,
               to_regprocedure('public.sponsor_week_key(timestamptz)') is not null and to_regprocedure('public.game_week_index(timestamptz)') is not null as clock),
-- rows that READ staff data: executed ONLY when the migrations exist (a statement that names a missing table would fail to parse), through query_to_xml
q(o, check_name, kind, sql) as (values
  (10, 'aktívni zamestnanci', 'info', 'select count(*) as c from public.staff_members where ended_at is null'),
  (11, 'ukončené kariéry', 'info', 'select count(*) as c from public.staff_members where ended_at is not null'),
  (12, 'dôvody ukončenia (prepustený / vymenený / zostup)', 'info', 'select coalesce(string_agg(end_reason || ''='' || n, '', ''), ''—'') as c from (select end_reason, count(*) n from public.staff_members where ended_at is not null group by 1) z'),
  (13, 'ANOMÁLIA: aktívny zamestnanec s profesiou nepovolenou v aktuálnej lige (má byť 0)', 'anomaly', 'select count(*) as c from public.staff_members m join public.profiles p on p.id = m.manager_id where m.ended_at is null and not public.staff_profession_unlocked(m.profession, p.league)'),
  (14, 'ANOMÁLIA: viac aktívnych zamestnancov v jednej profesii (má byť 0)', 'anomaly', 'select count(*) as c from (select manager_id, profession from public.staff_members where ended_at is null group by 1, 2 having count(*) > 1) d'),
  (15, 'ANOMÁLIA: ponuka použitá viac ako raz (má byť 0)', 'anomaly', 'select count(*) as c from (select offer_id from public.staff_members group by 1 having count(*) > 1) d'),
  (16, 'ANOMÁLIA: použitá ponuka nie je v stave taken (má byť 0)', 'anomaly', 'select count(*) as c from public.staff_members m join public.staff_offers o on o.id = m.offer_id where o.status <> ''taken'''),
  (17, 'ponuky aktuálneho obdobia (nedeľa Bratislava)', 'info', 'select count(*) as c from public.staff_offers where period = public.sponsor_week_key(clock_timestamp())'),
  (18, 'ponuky starších období (iba história, na trhu sa nezobrazujú)', 'info', 'select count(*) as c from public.staff_offers where period < public.sponsor_week_key(clock_timestamp())'),
  (19, 'kluby založené PRED začiatkom herného kalendára (vek klubu sa počíta od kalendára; má byť 0 alebo to vezmi na vedomie)', 'warn', 'select count(*) as c from public.profiles where created_at < public.game_season_one_start()::timestamptz'),
  (20, 'bonusy, ktoré nie sú neutrálne (má byť 0: nič sa zatiaľ neaplikuje)', 'warn', 'select count(*) as c from jsonb_each(public.staff_cfg(''bonuses'')) e(k, v) where (v ->> ''neutral'')::float8 is distinct from 1.0'),
  (21, 'základné platy (BALANCE_PLACEHOLDER)', 'info', 'select string_agg(k || ''='' || (v ->> ''baseSalary''), '', '') as c from jsonb_each(public.staff_cfg(''professions'')) e(k, v)'),
  (22, 'vypínač personálu', 'info', 'select case when enabled then ''ZAPNUTÝ'' else ''VYPNUTÝ (predvolené)'' end as c from public.staff_settings where id')
),
res as (select o, check_name, kind, case when (select ok from mig) then (xpath('/row/c/text()', query_to_xml(sql, false, true, '')))[1]::text end as val from q)
select check_name, status, detail from (
  select 1 as o, 'závislosť: tabuľky mien (migrácia akadémie 20261130_02)' as check_name, case when (select names from dep) then 'OK' else 'FAIL' end as status, 'personál používa existujúci generátor mien' as detail
  union all select 2, 'závislosť: hook process_manager_events_before_change', case when (select hook from dep) then 'OK' else 'FAIL' end, 'z migrácie zázemia 20261130_01 a akadémie'
  union all select 3, 'závislosť: sponsor_week_key a game_week_index', case when (select clock from dep) then 'OK' else 'FAIL' end, 'nedeľný kľúč Bratislava a herný týždeň'
  union all select 4, 'migrácie 07 a 08 nasadené', case when (select ok from mig) then 'OK' else 'INFO' end, case when (select ok from mig) then 'tabuľky, funkcie aj spúšťač existujú' else 'ešte nebežali: chýba ' || coalesce((select string_agg(name, ', ') from have where not ok), '') || coalesce((select string_agg(sig, ', ') from fnhave where not ok), '') end
  union all select 5, 'spúšťač po zmene ligy', case when exists (select 1 from pg_trigger where tgname = 'staff_profiles_league_after' and not tgisinternal) then 'OK' else 'INFO' end, 'migrácia 08: ukončí kariéru personálu pri zostupe k hernému dátumu'
  union all select 6, 'vypínač akadémie je NEZÁVISLÝ od personálu', 'INFO', case when to_regclass('public.academy_settings') is null then 'akadémia nie je nasadená' else (select case when enabled then 'akadémia ZAPNUTÁ' else 'akadémia VYPNUTÁ' end from public.academy_settings where id) end
  union all select r.o, r.check_name,
    case when r.val is null then 'INFO'
         when r.kind = 'anomaly' then case when r.val::bigint = 0 then 'OK' else 'FAIL' end
         when r.kind = 'warn' then case when r.val::bigint = 0 then 'OK' else 'WARN' end
         else 'INFO' end,
    coalesce(r.val, 'migrácie 07/08 ešte nebežali')
  from res r
) x order by o;
rollback;
