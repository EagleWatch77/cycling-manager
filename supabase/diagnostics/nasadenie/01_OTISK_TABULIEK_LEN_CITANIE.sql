-- =====================================================================================================================
-- OTLAČOK TABULIEK (LEN ČÍTANIE) – spusti PRED migráciami a ZNOVA PO nich, výsledky porovnaj stĺpec po stĺpci.
-- Supabase -> SQL Editor -> vlož celý súbor -> Run. Jeden SELECT. Nič nemení, nezobrazuje obsah riadkov (iba počet a kontrolný súčet md5).
--
-- AKO ČÍTAŤ stĺpec `ak_sa_zmeni`:
--   NESMIE_SA_ZMENIT   = po migráciách musí byť počet riadkov aj md5 IDENTICKÉ s behom „pred“ (nastavenia a vypínače, katalógy, trh, výsledky...).
--   LEN_PRI_HRE        = tabuľky, ktoré web mení pri otvorení stránok (spracovanie tréningu, stavu jazdca, generovanie ponúk sponzorov, registrácie...). Hra nemá cron:
--                        bez návštevy webu sa nemenia. Ak medzi dvoma behmi web nikto neotvoril, majú byť rovnaké aj tieto. Ak sa zmenia, pozri, či si web otvoril;
--                        ZMENA tu sama o sebe NIE JE chyba migrácie, kým ostatné skupiny sedia.
--   MIGRACIA_X3        = `player_facilities`: úrovne ×3 a nový stĺpec (md5 sa zmení, počet riadkov nie).
--   NOVA_TABULKA       = existuje len v behu „po“ (academy_*, staff_*, facility_*, ...): v poriadku.
-- Najspoľahlivejšie porovnanie: oba behy urob bez toho, aby si medzitým otvoril aplikáciu (prvý tesne pred prvou migráciou, druhý hneď po poslednej).
-- =====================================================================================================================
select c.relname as tabulka,
       case
         when c.relname = 'player_facilities' then 'MIGRACIA_X3'
         when c.relname ~ '^(academy_|staff_|facility_)' then 'NOVA_TABULKA'
         when c.relname in ('riders','training_plans','rider_training_progress','rider_weekly_state','rider_load_events','rider_career_events','rider_attribute_history',
                            'tour_registrations','bike_condition','sponsor_offers','sponsor_contracts','sponsor_player_state','sponsor_generator_log','rider_acquisitions',
                            'league_memberships','league_divisions','league_points','league_ms_status','season_transition_processing') then 'LEN_PRI_HRE'
         else 'NESMIE_SA_ZMENIT' end as ak_sa_zmeni,
       (xpath('/row/n/text()', query_to_xml(format('select count(*) as n from public.%I', c.relname), false, true, '')))[1]::text as riadkov,
       (xpath('/row/h/text()', query_to_xml(format('select coalesce(md5(string_agg(x::text, ''|'' order by x::text)), ''-'') as h from public.%I x', c.relname), false, true, '')))[1]::text as md5_obsahu
from pg_class c join pg_namespace n on n.oid = c.relnamespace
where n.nspname = 'public' and c.relkind = 'r'
order by 2, 1;
