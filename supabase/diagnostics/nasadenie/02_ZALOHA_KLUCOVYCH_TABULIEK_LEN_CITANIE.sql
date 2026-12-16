-- =====================================================================================================================
-- ZÁLOHA KĽÚČOVÝCH TABULIEK (LEN ČÍTANIE) – spusti PRED migráciami. Výsledok je jedna tabuľka (tabulka, riadkov, json).
-- V SQL Editore: Results -> Download CSV (alebo skopíruj) a ulož na bezpečné miesto MIMO repozitára (obsahuje tvoje herné dáta; nikdy ho nedávaj do Gitu).
-- Nič nemení. Chýbajúca tabuľka sa preskočí.
-- =====================================================================================================================
select t.tabulka,
       case when to_regclass('public.' || t.tabulka) is null then null
            else (xpath('/row/n/text()', query_to_xml(format('select count(*) as n from public.%I', t.tabulka), false, true, '')))[1]::text end as riadkov,
       case when to_regclass('public.' || t.tabulka) is null then null
            else (xpath('/row/j/text()', query_to_xml(format('select coalesce(json_agg(x), ''[]''::json)::text as j from public.%I x', t.tabulka), false, true, '')))[1]::text end as json
from (values ('player_facilities'),('riders'),('training_plans'),('rider_training_progress'),('tour_registrations'),('bike_condition'),
             ('sponsor_offers'),('sponsor_contracts'),('sponsor_player_state'),('rider_contracts'),('league_memberships'),('profiles'),
             ('development_model_settings'),('rider_state_settings'),('game_calendar_settings'),('sponsor_settings'),('rider_swap_settings')) as t(tabulka);
