-- ============================================================================
-- Youth academy, stage 2: data model, secure candidate generator, weekly offers, accept / reject / release.
-- Owner decisions O-A1..O-A9 (2026-11-30). TESTING values are marked "TESTING" and live ONLY in public.academy_config.
-- NOT RUN anywhere except the isolated test database. Production is not touched. The feature flag academy_settings.enabled is FALSE.
--
-- What this file does NOT contain (by owner rule): prices, penalties, wages, junior races (stage 5), automatic replacement (stage 6), market (stage 7).
-- Security model: every client call is a security definer RPC that reads auth.uid(); the hidden values (true attributes, Potential and
-- the other hidden traits, aptitudes, shape) live in tables WITHOUT any client grant. The candidate is generated inside the database
-- from the strong random source gen_random_uuid(); the client sends only an offer id.
-- Rollback: supabase/diagnostics/academy/ROLLBACK_academy_foundation.sql (drops only objects created here).
-- ============================================================================
begin;

do $guard$ begin
  if to_regclass('public.facility_scale_migration') is null then
    raise exception 'run 20261130_01_facility_scale_15.sql first (facility scale 1..15 and the academy building)';
  end if;
end $guard$;

-- 1. central configuration (the ONLY place with TESTING numbers; parity with lib/academy/config.ts is tested) --------------------------
create table if not exists public.academy_config (
  key   text primary key,
  value jsonb not null,
  note  text
);
alter table public.academy_config enable row level security;
revoke all on public.academy_config from public, anon, authenticated;

insert into public.academy_config (key, value, note) values
  ('capacity', '3', 'one academy per manager, shared by U19 and U23'),
  ('offer_valid_days', '7', 'a weekly candidate is valid for 7 days, no accumulation'),
  ('age_windows', '{"u19":[{"age":17,"min":40,"max":50,"share":50},{"age":18,"min":47,"max":57,"share":30},{"age":19,"min":54,"max":64,"share":20}],
                    "u23":[{"age":19,"min":45,"max":55,"share":30},{"age":20,"min":47,"max":57,"share":25},{"age":21,"min":49,"max":59,"share":20},{"age":22,"min":51,"max":61,"share":15},{"age":23,"min":53,"max":63,"share":10}]}', 'TESTING: age / OVR windows (simulation 2)'),
  ('potential_bands', '[{"min":1,"max":39,"share":35},{"min":40,"max":59,"share":45},{"min":60,"max":74,"share":14},{"min":75,"max":87,"share":4.5},{"min":88,"max":94,"share":1.2},{"min":95,"max":100,"share":0.3}]', 'same as rider/config.ts POTENTIAL_BANDS (5 stars = 88..94 + 95..100)'),
  ('training_bonus_pct', '[0,2,4,6,8,10,12,13,14,15,16,17,18,19,20]', 'TESTING: weekly training budget bonus by EFFECTIVE academy level 1..15'),
  ('training', '{"perSeason":10,"capacity":0.75,"readiness":100,"trainerCoefficient":1.0}', 'TESTING: trainer coefficient 1.00 (O-A8), readiness 100 % and no fatigue (O-A9), no Training Center bonus'),
  ('max_age', '{"u19":19,"u23":23}', 'oldest age a junior of the category may train at (he leaves when that season ends; stage 6)'),
  ('successor_extra_years', '1', 'a designated successor may stay one year longer (stage 6, not active)'),
  ('reveal_days', '{"performance":70,"techniqueTactics":140,"development":210}', 'real days since the junior joined (not game weeks)'),
  ('generator', '{"groupSd":3.5,"physOff":6,"techOff":-6,"tactOff":-8,"maxAttempts":600,"maxTacticsShift":40,"maxPhysShift":40,"absorbPhysShare":0.7,"absorbExpShare":0,"expFloor":1,"expCeiling":20,"targetSd":2.6,"typeDeltaMin":8,"typeDeltaRange":17,"weakShare":0.7,"physAptSpanMin":6,"physAptSpanRange":8,"techAptSpan":18,"shapeTactBoost":8,"shapeTechBoost":0,"noisePhys":3,"noiseTech":5,"noiseTact":4,"expMin":1,"expRange":19.999,"hiddenMean":50,"hiddenSd":20}', 'MARKET_GEN_CONFIG + LAUNCH_MARKET_CONFIG of the existing generator (launchMarket.ts)'),
  ('aptitude', '{"pBalanced":0.14,"balancedSd":0.07,"unevenSdMin":0.40,"unevenSdRange":0.50,"typeBias":0.25,"techLevelSd":0.15}', 'APTITUDE_CONFIG of aptitude.ts')
on conflict (key) do nothing;

create or replace function public.academy_cfg(p_key text) returns jsonb
language sql stable security definer set search_path = public as $$ select value from public.academy_config where key = p_key $$;
revoke all on function public.academy_cfg(text) from public, anon, authenticated;

-- 2. feature flag (default OFF; only the owner flips it with SQL) -------------------------------------------------------------------
create table if not exists public.academy_settings (
  id boolean primary key default true check (id),
  enabled boolean not null default false
);
insert into public.academy_settings (id, enabled) values (true, false) on conflict (id) do nothing;
alter table public.academy_settings enable row level security;
revoke all on public.academy_settings from public, anon, authenticated;

create or replace function public.academy_enabled() returns boolean
language sql stable security definer set search_path = public as $$ select coalesce((select enabled from public.academy_settings where id), false) $$;
revoke all on function public.academy_enabled() from public, anon, authenticated;
grant execute on function public.academy_enabled() to authenticated;

-- 3. names pool (copy of apps/web/src/lib/rider/data/names.json; the SQL generator cannot read files) -------------------------------
create table if not exists public.academy_countries (iso2 text primary key, name text not null, weight numeric not null check (weight > 0));
create table if not exists public.academy_first_names (iso2 text not null, ord int not null, name text not null, primary key (iso2, ord));
create table if not exists public.academy_surnames   (iso2 text not null, ord int not null, name text not null, primary key (iso2, ord));
alter table public.academy_countries enable row level security; alter table public.academy_first_names enable row level security; alter table public.academy_surnames enable row level security;
revoke all on public.academy_countries, public.academy_first_names, public.academy_surnames from public, anon, authenticated;
insert into public.academy_countries (iso2, name, weight) values
  ('SK', 'Slovakia', 4),
  ('CZ', 'Czechia', 4),
  ('PL', 'Poland', 6),
  ('FR', 'France', 10),
  ('IT', 'Italy', 10),
  ('ES', 'Spain', 9),
  ('BE', 'Belgium', 8),
  ('NL', 'Netherlands', 7),
  ('DE', 'Germany', 6),
  ('GB', 'United Kingdom', 5),
  ('US', 'United States', 7),
  ('CO', 'Colombia', 6),
  ('SI', 'Slovenia', 3),
  ('DK', 'Denmark', 4),
  ('NO', 'Norway', 3),
  ('AU', 'Australia', 8)
on conflict (iso2) do nothing;
insert into public.academy_first_names (iso2, ord, name) values
  ('SK', 0, 'Martin'),
  ('SK', 1, 'Peter'),
  ('SK', 2, 'Tomáš'),
  ('SK', 3, 'Michal'),
  ('SK', 4, 'Ján'),
  ('SK', 5, 'Marek'),
  ('SK', 6, 'Lukáš'),
  ('SK', 7, 'Samuel'),
  ('SK', 8, 'Jakub'),
  ('SK', 9, 'Filip'),
  ('SK', 10, 'Matej'),
  ('SK', 11, 'Patrik'),
  ('SK', 12, 'Dominik'),
  ('SK', 13, 'Adam'),
  ('SK', 14, 'Andrej'),
  ('SK', 15, 'Richard'),
  ('SK', 16, 'Dávid'),
  ('SK', 17, 'Oliver'),
  ('SK', 18, 'Matúš'),
  ('SK', 19, 'Erik'),
  ('CZ', 0, 'Jan'),
  ('CZ', 1, 'Jakub'),
  ('CZ', 2, 'Tomáš'),
  ('CZ', 3, 'Martin'),
  ('CZ', 4, 'Petr'),
  ('CZ', 5, 'Lukáš'),
  ('CZ', 6, 'David'),
  ('CZ', 7, 'Adam'),
  ('CZ', 8, 'Matěj'),
  ('CZ', 9, 'Ondřej'),
  ('CZ', 10, 'Filip'),
  ('CZ', 11, 'Michal'),
  ('CZ', 12, 'Dominik'),
  ('CZ', 13, 'Vojtěch'),
  ('CZ', 14, 'Daniel'),
  ('CZ', 15, 'Jiří'),
  ('CZ', 16, 'Marek'),
  ('CZ', 17, 'Patrik'),
  ('CZ', 18, 'Roman'),
  ('CZ', 19, 'Radek'),
  ('PL', 0, 'Jakub'),
  ('PL', 1, 'Kacper'),
  ('PL', 2, 'Mateusz'),
  ('PL', 3, 'Piotr'),
  ('PL', 4, 'Michał'),
  ('PL', 5, 'Tomasz'),
  ('PL', 6, 'Adam'),
  ('PL', 7, 'Paweł'),
  ('PL', 8, 'Bartosz'),
  ('PL', 9, 'Maciej'),
  ('PL', 10, 'Kamil'),
  ('PL', 11, 'Filip'),
  ('PL', 12, 'Szymon'),
  ('PL', 13, 'Dawid'),
  ('PL', 14, 'Patryk'),
  ('PL', 15, 'Łukasz'),
  ('PL', 16, 'Marcin'),
  ('PL', 17, 'Wojciech'),
  ('PL', 18, 'Rafał'),
  ('PL', 19, 'Daniel'),
  ('FR', 0, 'Lucas'),
  ('FR', 1, 'Hugo'),
  ('FR', 2, 'Louis'),
  ('FR', 3, 'Gabriel'),
  ('FR', 4, 'Arthur'),
  ('FR', 5, 'Jules'),
  ('FR', 6, 'Théo'),
  ('FR', 7, 'Nathan'),
  ('FR', 8, 'Mathis'),
  ('FR', 9, 'Maxime'),
  ('FR', 10, 'Antoine'),
  ('FR', 11, 'Alexandre'),
  ('FR', 12, 'Thomas'),
  ('FR', 13, 'Julien'),
  ('FR', 14, 'Clément'),
  ('FR', 15, 'Baptiste'),
  ('FR', 16, 'Romain'),
  ('FR', 17, 'Pierre'),
  ('FR', 18, 'Nicolas'),
  ('FR', 19, 'Florian'),
  ('IT', 0, 'Luca'),
  ('IT', 1, 'Matteo'),
  ('IT', 2, 'Marco'),
  ('IT', 3, 'Andrea'),
  ('IT', 4, 'Alessandro'),
  ('IT', 5, 'Francesco'),
  ('IT', 6, 'Davide'),
  ('IT', 7, 'Federico'),
  ('IT', 8, 'Simone'),
  ('IT', 9, 'Lorenzo'),
  ('IT', 10, 'Giovanni'),
  ('IT', 11, 'Stefano'),
  ('IT', 12, 'Giacomo'),
  ('IT', 13, 'Nicola'),
  ('IT', 14, 'Filippo'),
  ('IT', 15, 'Riccardo'),
  ('IT', 16, 'Antonio'),
  ('IT', 17, 'Michele'),
  ('IT', 18, 'Daniele'),
  ('IT', 19, 'Emanuele'),
  ('ES', 0, 'Alejandro'),
  ('ES', 1, 'Carlos'),
  ('ES', 2, 'Javier'),
  ('ES', 3, 'Daniel'),
  ('ES', 4, 'Sergio'),
  ('ES', 5, 'Pablo'),
  ('ES', 6, 'Álvaro'),
  ('ES', 7, 'David'),
  ('ES', 8, 'Adrián'),
  ('ES', 9, 'Mario'),
  ('ES', 10, 'Miguel'),
  ('ES', 11, 'Jorge'),
  ('ES', 12, 'Rubén'),
  ('ES', 13, 'Iván'),
  ('ES', 14, 'Raúl'),
  ('ES', 15, 'Marcos'),
  ('ES', 16, 'Diego'),
  ('ES', 17, 'Hugo'),
  ('ES', 18, 'Álex'),
  ('ES', 19, 'Óscar'),
  ('BE', 0, 'Wout'),
  ('BE', 1, 'Jasper'),
  ('BE', 2, 'Victor'),
  ('BE', 3, 'Lars'),
  ('BE', 4, 'Thomas'),
  ('BE', 5, 'Seppe'),
  ('BE', 6, 'Louis'),
  ('BE', 7, 'Arthur'),
  ('BE', 8, 'Mathias'),
  ('BE', 9, 'Thibau'),
  ('BE', 10, 'Tim'),
  ('BE', 11, 'Dries'),
  ('BE', 12, 'Jens'),
  ('BE', 13, 'Bram'),
  ('BE', 14, 'Sander'),
  ('BE', 15, 'Jonas'),
  ('BE', 16, 'Robbe'),
  ('BE', 17, 'Niels'),
  ('BE', 18, 'Florian'),
  ('BE', 19, 'Maxim'),
  ('NL', 0, 'Daan'),
  ('NL', 1, 'Bram'),
  ('NL', 2, 'Lars'),
  ('NL', 3, 'Jesse'),
  ('NL', 4, 'Tom'),
  ('NL', 5, 'Thijs'),
  ('NL', 6, 'Luuk'),
  ('NL', 7, 'Niels'),
  ('NL', 8, 'Joris'),
  ('NL', 9, 'Milan'),
  ('NL', 10, 'Koen'),
  ('NL', 11, 'Wout'),
  ('NL', 12, 'Sem'),
  ('NL', 13, 'Ruben'),
  ('NL', 14, 'Sven'),
  ('NL', 15, 'Timo'),
  ('NL', 16, 'Max'),
  ('NL', 17, 'Jeroen'),
  ('NL', 18, 'Bas'),
  ('NL', 19, 'Floris'),
  ('DE', 0, 'Lukas'),
  ('DE', 1, 'Jonas'),
  ('DE', 2, 'Felix'),
  ('DE', 3, 'Maximilian'),
  ('DE', 4, 'Leon'),
  ('DE', 5, 'Paul'),
  ('DE', 6, 'Nico'),
  ('DE', 7, 'Julian'),
  ('DE', 8, 'Tim'),
  ('DE', 9, 'Florian'),
  ('DE', 10, 'Simon'),
  ('DE', 11, 'David'),
  ('DE', 12, 'Jan'),
  ('DE', 13, 'Moritz'),
  ('DE', 14, 'Alexander'),
  ('DE', 15, 'Sebastian'),
  ('DE', 16, 'Philipp'),
  ('DE', 17, 'Tobias'),
  ('DE', 18, 'Marcel'),
  ('DE', 19, 'Fabian'),
  ('GB', 0, 'Oliver'),
  ('GB', 1, 'Jack'),
  ('GB', 2, 'Harry'),
  ('GB', 3, 'George'),
  ('GB', 4, 'Noah'),
  ('GB', 5, 'Charlie'),
  ('GB', 6, 'Thomas'),
  ('GB', 7, 'James'),
  ('GB', 8, 'William'),
  ('GB', 9, 'Daniel'),
  ('GB', 10, 'Ben'),
  ('GB', 11, 'Sam'),
  ('GB', 12, 'Luke'),
  ('GB', 13, 'Matthew'),
  ('GB', 14, 'Jacob'),
  ('GB', 15, 'Adam'),
  ('GB', 16, 'Ryan'),
  ('GB', 17, 'Connor'),
  ('GB', 18, 'Nathan'),
  ('GB', 19, 'Alex'),
  ('US', 0, 'James'),
  ('US', 1, 'Michael'),
  ('US', 2, 'John'),
  ('US', 3, 'Robert'),
  ('US', 4, 'David'),
  ('US', 5, 'William'),
  ('US', 6, 'Daniel'),
  ('US', 7, 'Matthew'),
  ('US', 8, 'Joseph'),
  ('US', 9, 'Andrew'),
  ('US', 10, 'Ryan'),
  ('US', 11, 'Joshua'),
  ('US', 12, 'Christopher'),
  ('US', 13, 'Nicholas'),
  ('US', 14, 'Tyler'),
  ('US', 15, 'Brandon'),
  ('US', 16, 'Justin'),
  ('US', 17, 'Ethan'),
  ('US', 18, 'Noah'),
  ('US', 19, 'Logan'),
  ('CO', 0, 'Juan'),
  ('CO', 1, 'Santiago'),
  ('CO', 2, 'Andrés'),
  ('CO', 3, 'Carlos'),
  ('CO', 4, 'Miguel'),
  ('CO', 5, 'Sebastián'),
  ('CO', 6, 'Daniel'),
  ('CO', 7, 'Alejandro'),
  ('CO', 8, 'David'),
  ('CO', 9, 'Felipe'),
  ('CO', 10, 'Nairo'),
  ('CO', 11, 'Esteban'),
  ('CO', 12, 'Camilo'),
  ('CO', 13, 'Jhon'),
  ('CO', 14, 'Diego'),
  ('CO', 15, 'Óscar'),
  ('CO', 16, 'Egan'),
  ('CO', 17, 'Brandon'),
  ('CO', 18, 'Cristian'),
  ('CO', 19, 'Wilson'),
  ('SI', 0, 'Tadej'),
  ('SI', 1, 'Primož'),
  ('SI', 2, 'Matej'),
  ('SI', 3, 'Luka'),
  ('SI', 4, 'Žiga'),
  ('SI', 5, 'Jan'),
  ('SI', 6, 'Jaka'),
  ('SI', 7, 'Miha'),
  ('SI', 8, 'Rok'),
  ('SI', 9, 'Nejc'),
  ('SI', 10, 'Blaž'),
  ('SI', 11, 'Anže'),
  ('SI', 12, 'Gregor'),
  ('SI', 13, 'Marko'),
  ('SI', 14, 'Domen'),
  ('SI', 15, 'Urban'),
  ('SI', 16, 'Tim'),
  ('SI', 17, 'Nik'),
  ('SI', 18, 'Klemen'),
  ('SI', 19, 'Aljaž'),
  ('DK', 0, 'Mads'),
  ('DK', 1, 'Jonas'),
  ('DK', 2, 'Magnus'),
  ('DK', 3, 'Kasper'),
  ('DK', 4, 'Frederik'),
  ('DK', 5, 'Rasmus'),
  ('DK', 6, 'Anders'),
  ('DK', 7, 'Mikkel'),
  ('DK', 8, 'Emil'),
  ('DK', 9, 'Mathias'),
  ('DK', 10, 'Nikolaj'),
  ('DK', 11, 'Lasse'),
  ('DK', 12, 'Søren'),
  ('DK', 13, 'Martin'),
  ('DK', 14, 'Jakob'),
  ('DK', 15, 'Christian'),
  ('DK', 16, 'Oliver'),
  ('DK', 17, 'Victor'),
  ('DK', 18, 'Sebastian'),
  ('DK', 19, 'Simon'),
  ('NO', 0, 'Tobias'),
  ('NO', 1, 'Jonas'),
  ('NO', 2, 'Andreas'),
  ('NO', 3, 'Kristoffer'),
  ('NO', 4, 'Alexander'),
  ('NO', 5, 'Sander'),
  ('NO', 6, 'Magnus'),
  ('NO', 7, 'Henrik'),
  ('NO', 8, 'Marius'),
  ('NO', 9, 'Eirik'),
  ('NO', 10, 'Martin'),
  ('NO', 11, 'Emil'),
  ('NO', 12, 'Mathias'),
  ('NO', 13, 'Ole'),
  ('NO', 14, 'Lars'),
  ('NO', 15, 'Vegard'),
  ('NO', 16, 'Fredrik'),
  ('NO', 17, 'Simen'),
  ('NO', 18, 'Thomas'),
  ('NO', 19, 'Bjørn'),
  ('AU', 0, 'Jack'),
  ('AU', 1, 'Luke'),
  ('AU', 2, 'Ben'),
  ('AU', 3, 'Michael'),
  ('AU', 4, 'Matthew'),
  ('AU', 5, 'Sam'),
  ('AU', 6, 'James'),
  ('AU', 7, 'Lachlan'),
  ('AU', 8, 'Caleb'),
  ('AU', 9, 'Cameron'),
  ('AU', 10, 'Thomas'),
  ('AU', 11, 'Nathan'),
  ('AU', 12, 'Daniel'),
  ('AU', 13, 'Ryan'),
  ('AU', 14, 'Mitchell'),
  ('AU', 15, 'Jay'),
  ('AU', 16, 'Chris'),
  ('AU', 17, 'Ethan'),
  ('AU', 18, 'Oliver'),
  ('AU', 19, 'William')
on conflict (iso2, ord) do nothing;
insert into public.academy_surnames (iso2, ord, name) values
  ('SK', 0, 'Novák'),
  ('SK', 1, 'Kováč'),
  ('SK', 2, 'Horváth'),
  ('SK', 3, 'Varga'),
  ('SK', 4, 'Tóth'),
  ('SK', 5, 'Nagy'),
  ('SK', 6, 'Baláž'),
  ('SK', 7, 'Molnár'),
  ('SK', 8, 'Lukáč'),
  ('SK', 9, 'Polák'),
  ('SK', 10, 'Hudák'),
  ('SK', 11, 'Kollár'),
  ('SK', 12, 'Šimko'),
  ('SK', 13, 'Kováčik'),
  ('SK', 14, 'Bartoš'),
  ('SK', 15, 'Mikula'),
  ('SK', 16, 'Urban'),
  ('SK', 17, 'Krištof'),
  ('SK', 18, 'Majer'),
  ('SK', 19, 'Benko'),
  ('SK', 20, 'Gajdoš'),
  ('SK', 21, 'Juhás'),
  ('SK', 22, 'Kučera'),
  ('SK', 23, 'Švec'),
  ('SK', 24, 'Blaško'),
  ('SK', 25, 'Pavlík'),
  ('SK', 26, 'Oravec'),
  ('SK', 27, 'Kmeť'),
  ('SK', 28, 'Valach'),
  ('SK', 29, 'Zeman'),
  ('CZ', 0, 'Novák'),
  ('CZ', 1, 'Svoboda'),
  ('CZ', 2, 'Novotný'),
  ('CZ', 3, 'Dvořák'),
  ('CZ', 4, 'Černý'),
  ('CZ', 5, 'Procházka'),
  ('CZ', 6, 'Kučera'),
  ('CZ', 7, 'Veselý'),
  ('CZ', 8, 'Horák'),
  ('CZ', 9, 'Němec'),
  ('CZ', 10, 'Marek'),
  ('CZ', 11, 'Pokorný'),
  ('CZ', 12, 'Pospíšil'),
  ('CZ', 13, 'Hájek'),
  ('CZ', 14, 'Král'),
  ('CZ', 15, 'Jelínek'),
  ('CZ', 16, 'Růžička'),
  ('CZ', 17, 'Beneš'),
  ('CZ', 18, 'Fiala'),
  ('CZ', 19, 'Sedláček'),
  ('CZ', 20, 'Doležal'),
  ('CZ', 21, 'Zeman'),
  ('CZ', 22, 'Kolář'),
  ('CZ', 23, 'Navrátil'),
  ('CZ', 24, 'Čermák'),
  ('CZ', 25, 'Vaněk'),
  ('CZ', 26, 'Urban'),
  ('CZ', 27, 'Blažek'),
  ('CZ', 28, 'Kříž'),
  ('CZ', 29, 'Kopecký'),
  ('PL', 0, 'Nowak'),
  ('PL', 1, 'Kowalski'),
  ('PL', 2, 'Wiśniewski'),
  ('PL', 3, 'Wójcik'),
  ('PL', 4, 'Kowalczyk'),
  ('PL', 5, 'Kamiński'),
  ('PL', 6, 'Lewandowski'),
  ('PL', 7, 'Zieliński'),
  ('PL', 8, 'Szymański'),
  ('PL', 9, 'Woźniak'),
  ('PL', 10, 'Dąbrowski'),
  ('PL', 11, 'Kozłowski'),
  ('PL', 12, 'Jankowski'),
  ('PL', 13, 'Mazur'),
  ('PL', 14, 'Wojciechowski'),
  ('PL', 15, 'Kwiatkowski'),
  ('PL', 16, 'Krawczyk'),
  ('PL', 17, 'Kaczmarek'),
  ('PL', 18, 'Piotrowski'),
  ('PL', 19, 'Grabowski'),
  ('PL', 20, 'Pawłowski'),
  ('PL', 21, 'Michalski'),
  ('PL', 22, 'Król'),
  ('PL', 23, 'Wieczorek'),
  ('PL', 24, 'Jabłoński'),
  ('PL', 25, 'Wróbel'),
  ('PL', 26, 'Nowicki'),
  ('PL', 27, 'Majewski'),
  ('PL', 28, 'Olszewski'),
  ('PL', 29, 'Stępień'),
  ('FR', 0, 'Martin'),
  ('FR', 1, 'Bernard'),
  ('FR', 2, 'Dubois'),
  ('FR', 3, 'Thomas'),
  ('FR', 4, 'Robert'),
  ('FR', 5, 'Richard'),
  ('FR', 6, 'Petit'),
  ('FR', 7, 'Durand'),
  ('FR', 8, 'Leroy'),
  ('FR', 9, 'Moreau'),
  ('FR', 10, 'Simon'),
  ('FR', 11, 'Laurent'),
  ('FR', 12, 'Lefebvre'),
  ('FR', 13, 'Michel'),
  ('FR', 14, 'Garcia'),
  ('FR', 15, 'David'),
  ('FR', 16, 'Bertrand'),
  ('FR', 17, 'Roux'),
  ('FR', 18, 'Vincent'),
  ('FR', 19, 'Fournier'),
  ('FR', 20, 'Morel'),
  ('FR', 21, 'Girard'),
  ('FR', 22, 'André'),
  ('FR', 23, 'Lefèvre'),
  ('FR', 24, 'Mercier'),
  ('FR', 25, 'Dupont'),
  ('FR', 26, 'Lambert'),
  ('FR', 27, 'Bonnet'),
  ('FR', 28, 'François'),
  ('FR', 29, 'Martinez'),
  ('IT', 0, 'Rossi'),
  ('IT', 1, 'Russo'),
  ('IT', 2, 'Ferrari'),
  ('IT', 3, 'Esposito'),
  ('IT', 4, 'Bianchi'),
  ('IT', 5, 'Romano'),
  ('IT', 6, 'Colombo'),
  ('IT', 7, 'Ricci'),
  ('IT', 8, 'Marino'),
  ('IT', 9, 'Greco'),
  ('IT', 10, 'Bruno'),
  ('IT', 11, 'Gallo'),
  ('IT', 12, 'Conti'),
  ('IT', 13, 'De Luca'),
  ('IT', 14, 'Costa'),
  ('IT', 15, 'Giordano'),
  ('IT', 16, 'Mancini'),
  ('IT', 17, 'Rizzo'),
  ('IT', 18, 'Lombardi'),
  ('IT', 19, 'Moretti'),
  ('IT', 20, 'Barbieri'),
  ('IT', 21, 'Fontana'),
  ('IT', 22, 'Santoro'),
  ('IT', 23, 'Mariani'),
  ('IT', 24, 'Rinaldi'),
  ('IT', 25, 'Caruso'),
  ('IT', 26, 'Ferrara'),
  ('IT', 27, 'Galli'),
  ('IT', 28, 'Martini'),
  ('IT', 29, 'Leone'),
  ('ES', 0, 'García'),
  ('ES', 1, 'Rodríguez'),
  ('ES', 2, 'González'),
  ('ES', 3, 'Fernández'),
  ('ES', 4, 'López'),
  ('ES', 5, 'Martínez'),
  ('ES', 6, 'Sánchez'),
  ('ES', 7, 'Pérez'),
  ('ES', 8, 'Gómez'),
  ('ES', 9, 'Martín'),
  ('ES', 10, 'Jiménez'),
  ('ES', 11, 'Ruiz'),
  ('ES', 12, 'Hernández'),
  ('ES', 13, 'Díaz'),
  ('ES', 14, 'Moreno'),
  ('ES', 15, 'Muñoz'),
  ('ES', 16, 'Álvarez'),
  ('ES', 17, 'Romero'),
  ('ES', 18, 'Alonso'),
  ('ES', 19, 'Gutiérrez'),
  ('ES', 20, 'Navarro'),
  ('ES', 21, 'Torres'),
  ('ES', 22, 'Domínguez'),
  ('ES', 23, 'Vázquez'),
  ('ES', 24, 'Ramos'),
  ('ES', 25, 'Gil'),
  ('ES', 26, 'Ramírez'),
  ('ES', 27, 'Serrano'),
  ('ES', 28, 'Blanco'),
  ('ES', 29, 'Molina'),
  ('BE', 0, 'Peeters'),
  ('BE', 1, 'Janssens'),
  ('BE', 2, 'Maes'),
  ('BE', 3, 'Jacobs'),
  ('BE', 4, 'Mertens'),
  ('BE', 5, 'Willems'),
  ('BE', 6, 'Claes'),
  ('BE', 7, 'Goossens'),
  ('BE', 8, 'Wouters'),
  ('BE', 9, 'De Smet'),
  ('BE', 10, 'De Smedt'),
  ('BE', 11, 'Vermeulen'),
  ('BE', 12, 'Vandamme'),
  ('BE', 13, 'Vercauteren'),
  ('BE', 14, 'Verhoeven'),
  ('BE', 15, 'Van den Broeck'),
  ('BE', 16, 'Van Damme'),
  ('BE', 17, 'De Clercq'),
  ('BE', 18, 'Aerts'),
  ('BE', 19, 'Vermeiren'),
  ('BE', 20, 'De Vos'),
  ('BE', 21, 'Van Acker'),
  ('BE', 22, 'Vandenberghe'),
  ('BE', 23, 'Van de Velde'),
  ('BE', 24, 'Dierckx'),
  ('BE', 25, 'Ceulemans'),
  ('BE', 26, 'Vercammen'),
  ('BE', 27, 'Van Loon'),
  ('BE', 28, 'Boonen'),
  ('BE', 29, 'Verstraete'),
  ('NL', 0, 'De Jong'),
  ('NL', 1, 'Jansen'),
  ('NL', 2, 'De Vries'),
  ('NL', 3, 'Van den Berg'),
  ('NL', 4, 'Van Dijk'),
  ('NL', 5, 'Bakker'),
  ('NL', 6, 'Janssen'),
  ('NL', 7, 'Visser'),
  ('NL', 8, 'Smit'),
  ('NL', 9, 'Meijer'),
  ('NL', 10, 'De Boer'),
  ('NL', 11, 'Mulder'),
  ('NL', 12, 'De Groot'),
  ('NL', 13, 'Bos'),
  ('NL', 14, 'Vos'),
  ('NL', 15, 'Peters'),
  ('NL', 16, 'Hendriks'),
  ('NL', 17, 'Van Leeuwen'),
  ('NL', 18, 'Dekker'),
  ('NL', 19, 'Brouwer'),
  ('NL', 20, 'De Wit'),
  ('NL', 21, 'Dijkstra'),
  ('NL', 22, 'Smits'),
  ('NL', 23, 'De Graaf'),
  ('NL', 24, 'Van der Meer'),
  ('NL', 25, 'Van der Linden'),
  ('NL', 26, 'Kok'),
  ('NL', 27, 'Jacobs'),
  ('NL', 28, 'De Haan'),
  ('NL', 29, 'Verhoeven'),
  ('DE', 0, 'Müller'),
  ('DE', 1, 'Schmidt'),
  ('DE', 2, 'Schneider'),
  ('DE', 3, 'Fischer'),
  ('DE', 4, 'Weber'),
  ('DE', 5, 'Meyer'),
  ('DE', 6, 'Wagner'),
  ('DE', 7, 'Becker'),
  ('DE', 8, 'Schulz'),
  ('DE', 9, 'Hoffmann'),
  ('DE', 10, 'Schäfer'),
  ('DE', 11, 'Koch'),
  ('DE', 12, 'Bauer'),
  ('DE', 13, 'Richter'),
  ('DE', 14, 'Klein'),
  ('DE', 15, 'Wolf'),
  ('DE', 16, 'Schröder'),
  ('DE', 17, 'Neumann'),
  ('DE', 18, 'Schwarz'),
  ('DE', 19, 'Zimmermann'),
  ('DE', 20, 'Braun'),
  ('DE', 21, 'Krüger'),
  ('DE', 22, 'Hofmann'),
  ('DE', 23, 'Hartmann'),
  ('DE', 24, 'Lange'),
  ('DE', 25, 'Schmitt'),
  ('DE', 26, 'Werner'),
  ('DE', 27, 'Schmitz'),
  ('DE', 28, 'Krause'),
  ('DE', 29, 'Meier'),
  ('GB', 0, 'Smith'),
  ('GB', 1, 'Jones'),
  ('GB', 2, 'Taylor'),
  ('GB', 3, 'Brown'),
  ('GB', 4, 'Williams'),
  ('GB', 5, 'Wilson'),
  ('GB', 6, 'Johnson'),
  ('GB', 7, 'Davies'),
  ('GB', 8, 'Robinson'),
  ('GB', 9, 'Wright'),
  ('GB', 10, 'Thompson'),
  ('GB', 11, 'Evans'),
  ('GB', 12, 'Walker'),
  ('GB', 13, 'White'),
  ('GB', 14, 'Roberts'),
  ('GB', 15, 'Green'),
  ('GB', 16, 'Hall'),
  ('GB', 17, 'Thomas'),
  ('GB', 18, 'Clarke'),
  ('GB', 19, 'Jackson'),
  ('GB', 20, 'Wood'),
  ('GB', 21, 'Harris'),
  ('GB', 22, 'Edwards'),
  ('GB', 23, 'Turner'),
  ('GB', 24, 'Martin'),
  ('GB', 25, 'Cooper'),
  ('GB', 26, 'Hill'),
  ('GB', 27, 'Ward'),
  ('GB', 28, 'Morris'),
  ('GB', 29, 'Moore'),
  ('US', 0, 'Smith'),
  ('US', 1, 'Johnson'),
  ('US', 2, 'Williams'),
  ('US', 3, 'Brown'),
  ('US', 4, 'Jones'),
  ('US', 5, 'Garcia'),
  ('US', 6, 'Miller'),
  ('US', 7, 'Davis'),
  ('US', 8, 'Rodriguez'),
  ('US', 9, 'Martinez'),
  ('US', 10, 'Hernandez'),
  ('US', 11, 'Lopez'),
  ('US', 12, 'Gonzalez'),
  ('US', 13, 'Wilson'),
  ('US', 14, 'Anderson'),
  ('US', 15, 'Thomas'),
  ('US', 16, 'Taylor'),
  ('US', 17, 'Moore'),
  ('US', 18, 'Jackson'),
  ('US', 19, 'Martin'),
  ('US', 20, 'Lee'),
  ('US', 21, 'Perez'),
  ('US', 22, 'Thompson'),
  ('US', 23, 'White'),
  ('US', 24, 'Harris'),
  ('US', 25, 'Sanchez'),
  ('US', 26, 'Clark'),
  ('US', 27, 'Ramirez'),
  ('US', 28, 'Lewis'),
  ('US', 29, 'Robinson'),
  ('CO', 0, 'Rodríguez'),
  ('CO', 1, 'Gómez'),
  ('CO', 2, 'González'),
  ('CO', 3, 'Martínez'),
  ('CO', 4, 'García'),
  ('CO', 5, 'López'),
  ('CO', 6, 'Hernández'),
  ('CO', 7, 'Sánchez'),
  ('CO', 8, 'Ramírez'),
  ('CO', 9, 'Pérez'),
  ('CO', 10, 'Díaz'),
  ('CO', 11, 'Torres'),
  ('CO', 12, 'Muñoz'),
  ('CO', 13, 'Rojas'),
  ('CO', 14, 'Moreno'),
  ('CO', 15, 'Vargas'),
  ('CO', 16, 'Ortiz'),
  ('CO', 17, 'Jiménez'),
  ('CO', 18, 'Castro'),
  ('CO', 19, 'Álvarez'),
  ('CO', 20, 'Romero'),
  ('CO', 21, 'Suárez'),
  ('CO', 22, 'Ruiz'),
  ('CO', 23, 'Herrera'),
  ('CO', 24, 'Medina'),
  ('CO', 25, 'Agudelo'),
  ('CO', 26, 'Cárdenas'),
  ('CO', 27, 'Quintero'),
  ('CO', 28, 'Restrepo'),
  ('CO', 29, 'Giraldo'),
  ('SI', 0, 'Novak'),
  ('SI', 1, 'Horvat'),
  ('SI', 2, 'Kovačič'),
  ('SI', 3, 'Krajnc'),
  ('SI', 4, 'Zupančič'),
  ('SI', 5, 'Kovač'),
  ('SI', 6, 'Potočnik'),
  ('SI', 7, 'Mlakar'),
  ('SI', 8, 'Vidmar'),
  ('SI', 9, 'Kos'),
  ('SI', 10, 'Golob'),
  ('SI', 11, 'Turk'),
  ('SI', 12, 'Božič'),
  ('SI', 13, 'Kralj'),
  ('SI', 14, 'Korošec'),
  ('SI', 15, 'Bizjak'),
  ('SI', 16, 'Zajc'),
  ('SI', 17, 'Kocjan'),
  ('SI', 18, 'Kastelic'),
  ('SI', 19, 'Petek'),
  ('SI', 20, 'Kavčič'),
  ('SI', 21, 'Rozman'),
  ('SI', 22, 'Kuhar'),
  ('SI', 23, 'Jereb'),
  ('SI', 24, 'Kolar'),
  ('SI', 25, 'Žagar'),
  ('SI', 26, 'Pogačar'),
  ('SI', 27, 'Roglič'),
  ('SI', 28, 'Mohorič'),
  ('SI', 29, 'Tratnik'),
  ('DK', 0, 'Jensen'),
  ('DK', 1, 'Nielsen'),
  ('DK', 2, 'Hansen'),
  ('DK', 3, 'Pedersen'),
  ('DK', 4, 'Andersen'),
  ('DK', 5, 'Christensen'),
  ('DK', 6, 'Larsen'),
  ('DK', 7, 'Sørensen'),
  ('DK', 8, 'Rasmussen'),
  ('DK', 9, 'Jørgensen'),
  ('DK', 10, 'Petersen'),
  ('DK', 11, 'Madsen'),
  ('DK', 12, 'Kristensen'),
  ('DK', 13, 'Olsen'),
  ('DK', 14, 'Thomsen'),
  ('DK', 15, 'Christiansen'),
  ('DK', 16, 'Poulsen'),
  ('DK', 17, 'Johansen'),
  ('DK', 18, 'Møller'),
  ('DK', 19, 'Mortensen'),
  ('DK', 20, 'Knudsen'),
  ('DK', 21, 'Jakobsen'),
  ('DK', 22, 'Jacobsen'),
  ('DK', 23, 'Mikkelsen'),
  ('DK', 24, 'Frederiksen'),
  ('DK', 25, 'Laursen'),
  ('DK', 26, 'Henriksen'),
  ('DK', 27, 'Lund'),
  ('DK', 28, 'Holm'),
  ('DK', 29, 'Schmidt'),
  ('NO', 0, 'Hansen'),
  ('NO', 1, 'Johansen'),
  ('NO', 2, 'Olsen'),
  ('NO', 3, 'Larsen'),
  ('NO', 4, 'Andersen'),
  ('NO', 5, 'Pedersen'),
  ('NO', 6, 'Nilsen'),
  ('NO', 7, 'Kristiansen'),
  ('NO', 8, 'Jensen'),
  ('NO', 9, 'Karlsen'),
  ('NO', 10, 'Johnsen'),
  ('NO', 11, 'Pettersen'),
  ('NO', 12, 'Eriksen'),
  ('NO', 13, 'Berg'),
  ('NO', 14, 'Haugen'),
  ('NO', 15, 'Hagen'),
  ('NO', 16, 'Johannessen'),
  ('NO', 17, 'Andreassen'),
  ('NO', 18, 'Jacobsen'),
  ('NO', 19, 'Dahl'),
  ('NO', 20, 'Jørgensen'),
  ('NO', 21, 'Henriksen'),
  ('NO', 22, 'Lund'),
  ('NO', 23, 'Halvorsen'),
  ('NO', 24, 'Sørensen'),
  ('NO', 25, 'Jakobsen'),
  ('NO', 26, 'Moen'),
  ('NO', 27, 'Gundersen'),
  ('NO', 28, 'Iversen'),
  ('NO', 29, 'Strand'),
  ('AU', 0, 'Smith'),
  ('AU', 1, 'Jones'),
  ('AU', 2, 'Williams'),
  ('AU', 3, 'Brown'),
  ('AU', 4, 'Wilson'),
  ('AU', 5, 'Taylor'),
  ('AU', 6, 'Johnson'),
  ('AU', 7, 'White'),
  ('AU', 8, 'Martin'),
  ('AU', 9, 'Anderson'),
  ('AU', 10, 'Thompson'),
  ('AU', 11, 'Thomas'),
  ('AU', 12, 'Walker'),
  ('AU', 13, 'Harris'),
  ('AU', 14, 'Lee'),
  ('AU', 15, 'Ryan'),
  ('AU', 16, 'Robinson'),
  ('AU', 17, 'Kelly'),
  ('AU', 18, 'King'),
  ('AU', 19, 'Davis'),
  ('AU', 20, 'Wright'),
  ('AU', 21, 'Evans'),
  ('AU', 22, 'Green'),
  ('AU', 23, 'Baker'),
  ('AU', 24, 'Hall'),
  ('AU', 25, 'Young'),
  ('AU', 26, 'Turner'),
  ('AU', 27, 'Hill'),
  ('AU', 28, 'Campbell'),
  ('AU', 29, 'Mitchell')
on conflict (iso2, ord) do nothing;

-- 4. randomness: ONE source. Production: gen_random_uuid() (cryptographically strong, server side). Tests replace ONLY this function inside the
--    test database. There is no client-settable seed or GUC, so a client cannot steer the draw. 48 usable bits (the 13th hex digit of a uuid is the version).
create or replace function public.academy_rand() returns float8
language sql volatile as $$
  select (('x' || substr(replace(gen_random_uuid()::text, '-', ''), 1, 12))::bit(48)::bigint)::float8 / 281474976710656.0
$$;
-- sum of 6 uniforms, centred: same as gauss() in initialMarket.ts
create or replace function public.academy_gauss() returns float8
language plpgsql volatile as $$
declare s float8 := 0; i int;
begin for i in 1..6 loop s := s + public.academy_rand(); end loop; return (s - 3) / 0.7071; end $$;
-- Box-Muller: same as normal() in aptitude.ts
create or replace function public.academy_normal() returns float8
language plpgsql volatile as $$
declare a float8 := public.academy_rand(); b float8 := public.academy_rand();
begin return sqrt(-2 * ln(greatest(a, 1e-12))) * cos(2 * pi() * b); end $$;
-- Math.round (half up, also for negatives), result stays float8
create or replace function public.academy_round(p float8) returns float8 language sql immutable as $$ select floor(p + 0.5) $$;
create or replace function public.academy_attr(p float8) returns int language sql immutable as $$ select greatest(1, least(200, floor(p + 0.5)))::int $$;

create or replace function public.academy_shape_name(p_shape int) returns text language sql immutable as $$
  select (array['climber','sprinter','timeTrial','puncheur','classics','rouleur','allrounder'])[p_shape + 1] $$;
-- strong / weak attributes of the production SHAPES (rider/config.ts), ALL groups
create or replace function public.academy_shape_strong(p_shape text) returns text[] language sql immutable as $$
  select case p_shape
    when 'allrounder' then array['endurance','positioning','experience']
    when 'rouleur' then array['flat','endurance','positioning','breakawaySkill']
    when 'climber' then array['climbing','hills','acceleration']
    when 'puncheur' then array['hills','acceleration','attackTiming','reaction']
    when 'sprinter' then array['sprint','flat','acceleration']
    when 'timeTrial' then array['flat','endurance','energyManagement','timeTrial']
    when 'classics' then array['roughSurface','packRiding','bikeHandling','positioning','wetHandling']
    else array[]::text[] end $$;
create or replace function public.academy_shape_weak(p_shape text) returns text[] language sql immutable as $$
  select case p_shape
    when 'rouleur' then array['climbing','hills'] when 'climber' then array['flat','sprint'] when 'puncheur' then array['flat','endurance']
    when 'sprinter' then array['climbing','hills'] when 'timeTrial' then array['climbing','sprint'] when 'classics' then array['climbing','sprint']
    else array[]::text[] end $$;

-- aptitude profile (13 values in [-1,1]); port of generateAptitudeProfile()
create or replace function public.academy_aptitude_group(p_n int, p_bias float8[], p_level_sd float8, p_cfg jsonb) returns float8[]
language plpgsql volatile as $$
declare v_bal boolean := public.academy_rand() < (p_cfg ->> 'pBalanced')::float8; v_sd float8; v_level float8; v float8[] := array[]::float8[]; i int; m float8; x float8;
begin
  v_sd := case when v_bal then (p_cfg ->> 'balancedSd')::float8 else (p_cfg ->> 'unevenSdMin')::float8 + (p_cfg ->> 'unevenSdRange')::float8 * public.academy_rand() end;
  v_level := p_level_sd * public.academy_normal();
  for i in 1..p_n loop v := v || (v_sd * public.academy_normal() + case when v_bal then 0 else p_bias[i] end); end loop;
  if p_level_sd = 0 then select avg(e) into m from unnest(v) e; for i in 1..p_n loop v[i] := v[i] - m; end loop; end if;
  for i in 1..p_n loop x := greatest(-1, least(1, v[i] + v_level)); v[i] := round((x * 100)::numeric)::float8 / 100; end loop;
  return v;
end $$;
create or replace function public.academy_aptitude(p_shape int) returns jsonb
language plpgsql volatile as $$
declare
  c jsonb := public.academy_cfg('aptitude'); phys text[] := array['climbing','hills','flat','sprint','timeTrial','endurance','acceleration'];
  tech text[] := array['descending','bikeHandling','cornering','packRiding','wetHandling','roughSurface'];
  sh text := public.academy_shape_name(p_shape); bias float8[] := array[]::float8[]; k text; i int; pv float8[]; tv float8[]; o jsonb := '{}'::jsonb;
begin
  foreach k in array phys loop
    bias := bias || case when p_shape = 6 then 0::float8 when k = any (public.academy_shape_strong(sh)) then (c ->> 'typeBias')::float8
                         when k = any (public.academy_shape_weak(sh)) then -(c ->> 'typeBias')::float8 else 0::float8 end;
  end loop;
  pv := public.academy_aptitude_group(7, bias, 0, c);
  tv := public.academy_aptitude_group(6, array[0,0,0,0,0,0]::float8[], (c ->> 'techLevelSd')::float8, c);
  for i in 1..7 loop o := o || jsonb_build_object(phys[i], pv[i]); end loop;
  for i in 1..6 loop o := o || jsonb_build_object(tech[i], tv[i]); end loop;
  return o;
end $$;

-- one attribute candidate; port of candidate() in initialMarket.ts
create or replace function public.academy_candidate_attrs(p_shape int, p_apt jsonb, p_l float8, p_lt float8, p_lc float8, c jsonb) returns jsonb
language plpgsql volatile as $$
declare
  phys text[] := array['climbing','hills','flat','sprint','timeTrial','endurance','acceleration'];
  tech text[] := array['descending','bikeHandling','cornering','packRiding','wetHandling','roughSurface'];
  tact text[] := array['positioning','attackTiming','reaction','energyManagement','breakawaySkill'];
  sh text := public.academy_shape_name(p_shape); st text[] := public.academy_shape_strong(sh); wk text[] := public.academy_shape_weak(sh);
  v_delta float8; v_span float8; a jsonb := '{}'::jsonb; k text;
begin
  v_delta := case when p_shape = 6 then 0 else (c ->> 'typeDeltaMin')::float8 + (c ->> 'typeDeltaRange')::float8 * public.academy_rand() end;
  v_span := (c ->> 'physAptSpanMin')::float8 + (c ->> 'physAptSpanRange')::float8 * public.academy_rand();
  foreach k in array phys loop
    a := a || jsonb_build_object(k, public.academy_attr(p_l + case when k = any (st) then v_delta else 0 end - case when k = any (wk) then (c ->> 'weakShare')::float8 * v_delta else 0 end
         + v_span * (p_apt ->> k)::float8 + (c ->> 'noisePhys')::float8 * public.academy_gauss()));
  end loop;
  foreach k in array tech loop
    a := a || jsonb_build_object(k, public.academy_attr(p_lt + (c ->> 'techAptSpan')::float8 * (p_apt ->> k)::float8 + case when k = any (st) then (c ->> 'shapeTechBoost')::float8 else 0 end
         + (c ->> 'noiseTech')::float8 * public.academy_gauss()));
  end loop;
  foreach k in array tact loop
    a := a || jsonb_build_object(k, public.academy_attr(p_lc + case when k = any (st) then (c ->> 'shapeTactBoost')::float8 else 0 end + (c ->> 'noiseTact')::float8 * public.academy_gauss()));
  end loop;
  a := a || jsonb_build_object('experience', public.academy_attr((c ->> 'expMin')::float8 + (c ->> 'expRange')::float8 * public.academy_rand()));
  return a;
end $$;

create or replace function public.academy_potential() returns int
language plpgsql volatile as $$
declare u float8 := public.academy_rand() * 100; acc float8 := 0; b jsonb;
begin
  for b in select value from jsonb_array_elements(public.academy_cfg('potential_bands')) loop
    acc := acc + (b ->> 'share')::float8;
    if u < acc then return (b ->> 'min')::int + floor(public.academy_rand() * ((b ->> 'max')::int - (b ->> 'min')::int + 1))::int; end if;
  end loop;
  return 100;
end $$;

-- the whole candidate (port of generateMarketRider with LAUNCH_MARKET_CONFIG; the OVR window comes from the academy age window).
-- Returns public AND hidden values: callable only by the database owner (no client grant).
create or replace function public.academy_generate_candidate(p_kind text) returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare
  c jsonb := public.academy_cfg('generator'); w jsonb; wr jsonb; u float8; acc float8 := 0; v_age int; v_min int; v_max int; v_centre float8;
  v_tot numeric; v_ord int; v_r float8; v_iso text; v_cname text; v_first text; v_sur text; v_n int; v_shape int; v_apt jsonb; v_hid jsonb := '{}'::jsonb; hk text;
  phys text[] := array['climbing','hills','flat','sprint','timeTrial','endurance','acceleration'];
  tact text[] := array['positioning','attackTiming','reaction','energyManagement','breakawaySkill'];
  v_lp float8; v_lt float8; v_lc float8; attrs jsonb; t jsonb; target float8; dlt float8; d_phys int; d_exp int; d_tact int; tries int; kk int; k text; g int; sgn int;
begin
  if p_kind not in ('u19', 'u23') then raise exception 'bad_kind'; end if;
  w := public.academy_cfg('age_windows') -> p_kind;
  -- age by share
  u := public.academy_rand() * (select sum((e ->> 'share')::float8) from jsonb_array_elements(w) e);
  for wr in select value from jsonb_array_elements(w) loop
    acc := acc + (wr ->> 'share')::float8; v_age := (wr ->> 'age')::int; v_min := (wr ->> 'min')::int; v_max := (wr ->> 'max')::int;
    exit when u < acc;
  end loop;
  v_centre := (v_min + v_max) / 2.0;
  -- country by weight, names
  select sum(weight) into v_tot from public.academy_countries;
  v_r := public.academy_rand() * v_tot::float8;
  for v_iso, v_cname, v_tot in select iso2, name, weight from public.academy_countries order by iso2 loop
    v_r := v_r - v_tot::float8; exit when v_r <= 0;
  end loop;
  if not exists (select 1 from public.academy_first_names where iso2 = v_iso) then v_iso := 'SK'; select name into v_cname from public.academy_countries where iso2 = 'SK'; end if;
  select count(*) into v_n from public.academy_first_names where iso2 = v_iso;
  v_ord := floor(public.academy_rand() * v_n)::int;     -- drawn ONCE (a volatile call inside WHERE would be re-drawn for every row)
  select name into v_first from public.academy_first_names where iso2 = v_iso and ord = v_ord;
  select count(*) into v_n from public.academy_surnames where iso2 = v_iso;
  v_ord := floor(public.academy_rand() * v_n)::int;
  select name into v_sur from public.academy_surnames where iso2 = v_iso and ord = v_ord;
  v_shape := floor(public.academy_rand() * 7)::int;
  v_apt := public.academy_aptitude(v_shape);
  -- hidden traits: potential from the bands, the others N(50, 20) on 1..100
  foreach hk in array array['potential','trainability','professionalism','recovery','vitality'] loop
    v_hid := v_hid || jsonb_build_object(hk, case when hk = 'potential' then public.academy_potential()
      else greatest(1, least(100, floor((c ->> 'hiddenMean')::float8 + (c ->> 'hiddenSd')::float8 * public.academy_gauss() + 0.5)))::int end);
  end loop;
  v_lp := v_centre + (c ->> 'physOff')::float8 + (c ->> 'groupSd')::float8 * public.academy_gauss();
  v_lt := v_centre + (c ->> 'techOff')::float8 + (c ->> 'groupSd')::float8 * public.academy_gauss();
  v_lc := v_centre + (c ->> 'tactOff')::float8 + (c ->> 'groupSd')::float8 * public.academy_gauss();
  attrs := public.academy_candidate_attrs(v_shape, v_apt, v_lp, v_lt, v_lc, c);
  -- rejection sampling on REAL attributes (the physical block and the tactics share the difference to a target inside the window)
  for tries in 0 .. (c ->> 'maxAttempts')::int - 1 loop
    target := v_centre + (c ->> 'targetSd')::float8 * public.academy_gauss();
    for kk in 0..19 loop exit when not (target < v_min - 0.5 or target > v_max + 0.5); target := v_centre + (c ->> 'targetSd')::float8 * public.academy_gauss(); end loop;
    dlt := target - public.rider_overall_rating(attrs);
    d_phys := floor((c ->> 'absorbPhysShare')::float8 * dlt / 0.60 + 0.5)::int;
    d_exp  := floor((c ->> 'absorbExpShare')::float8 * dlt / 0.15 + 0.5)::int;
    d_tact := floor((1 - (c ->> 'absorbPhysShare')::float8 - (c ->> 'absorbExpShare')::float8) * dlt / 0.15 + 0.5)::int;
    if abs(d_tact) <= (c ->> 'maxTacticsShift')::float8 and abs(d_phys) <= (c ->> 'maxPhysShift')::float8 then
      t := attrs;
      foreach k in array phys loop t := jsonb_set(t, array[k], to_jsonb(public.academy_attr(((t ->> k)::int + d_phys)::float8))); end loop;
      foreach k in array tact loop t := jsonb_set(t, array[k], to_jsonb(public.academy_attr(((t ->> k)::int + d_tact)::float8))); end loop;
      t := jsonb_set(t, '{experience}', to_jsonb(greatest((c ->> 'expFloor')::int, least((c ->> 'expCeiling')::int, (t ->> 'experience')::int + d_exp))));
      if public.rider_overall_rating(t) between v_min and v_max then attrs := t; exit; end if;
    end if;
    v_lp := v_centre + (c ->> 'physOff')::float8 + (c ->> 'groupSd')::float8 * public.academy_gauss();
    v_lt := v_centre + (c ->> 'techOff')::float8 + (c ->> 'groupSd')::float8 * public.academy_gauss();
    v_lc := v_centre + (c ->> 'tactOff')::float8 + (c ->> 'groupSd')::float8 * public.academy_gauss();
    attrs := public.academy_candidate_attrs(v_shape, v_apt, v_lp, v_lt, v_lc, c);
  end loop;
  g := 0;
  while public.rider_overall_rating(attrs) not between v_min and v_max and g < 60 loop   -- practically never
    sgn := case when public.rider_overall_rating(attrs) < v_min then 1 else -1 end;
    for k in select key from jsonb_each(attrs) where key <> 'experience' loop attrs := jsonb_set(attrs, array[k], to_jsonb(public.academy_attr(((attrs ->> k)::int + sgn)::float8))); end loop;
    g := g + 1;
  end loop;
  if public.rider_overall_rating(attrs) not between v_min and v_max then raise exception 'academy_generation_failed'; end if;
  return jsonb_build_object('first_name', v_first, 'surname', v_sur, 'country_iso2', v_iso, 'country_name', v_cname, 'age', v_age, 'window_min', v_min, 'window_max', v_max,
    'shape', public.academy_shape_name(v_shape), 'attributes', attrs, 'ovr', public.rider_overall_rating(attrs), 'hidden', v_hid, 'aptitude', v_apt);
end $$;

-- 5. tables ------------------------------------------------------------------------------------------------------------------------
-- weekly offer: only PUBLIC fields (name, nationality, age, OVR). One offer per manager and week (Sunday 00:00 Europe/Bratislava = sponsor_week_key).
create table if not exists public.academy_offers (
  id          uuid primary key default gen_random_uuid(),
  manager_id  uuid not null references auth.users (id) on delete cascade,
  week_key    date not null,
  kind        text not null check (kind in ('u19', 'u23')),
  first_name  text not null, surname text not null, country_iso2 text not null, country_name text not null,
  age         int  not null, ovr int not null,
  status      text not null default 'open' check (status in ('open', 'accepted', 'rejected', 'expired')),
  created_at  timestamptz not null default now(),
  valid_until timestamptz not null,
  decided_at  timestamptz,
  unique (manager_id, week_key)
);
create table if not exists public.academy_offer_hidden (
  offer_id uuid primary key references public.academy_offers (id) on delete cascade,
  payload  jsonb not null     -- the whole generator result (true attributes, hidden traits, aptitude, shape)
);
-- the junior: public fields only; ovr is kept up to date by training (stage 3). No row is ever changed by a season rollover.
create table if not exists public.academy_riders (
  id          uuid primary key default gen_random_uuid(),
  manager_id  uuid not null references auth.users (id) on delete cascade,
  offer_id    uuid not null unique references public.academy_offers (id),
  kind        text not null check (kind in ('u19', 'u23')),
  first_name  text not null, surname text not null, country_iso2 text not null, country_name text not null,
  joined_age  int  not null, joined_season int not null,   -- the age is DERIVED (academy_age()): joined_age + seasons since joined_season, so late training catch-up uses the right age
  ovr         int  not null,
  status      text not null default 'active' check (status in ('active', 'released', 'departed')),
  accepted_at timestamptz not null default now(),
  left_at     timestamptz
);
create index if not exists academy_riders_manager_idx on public.academy_riders (manager_id, status);
create table if not exists public.academy_rider_hidden (
  rider_id uuid primary key references public.academy_riders (id) on delete cascade,
  attributes jsonb not null, shape text not null, aptitude jsonb not null,
  potential int not null, trainability int not null, professionalism int not null, recovery int not null, vitality int not null
);
create table if not exists public.academy_ovr_history (
  id bigint generated always as identity primary key,
  rider_id uuid not null references public.academy_riders (id) on delete cascade,
  at timestamptz not null default now(), game_week int, ovr int not null, reason text not null
);
create table if not exists public.academy_events (
  id bigint generated always as identity primary key,
  manager_id uuid not null, rider_id uuid, offer_id uuid, kind text not null, created_at timestamptz not null default now()
);
create index if not exists academy_events_manager_idx on public.academy_events (manager_id, created_at);

alter table public.academy_offers enable row level security;       alter table public.academy_offer_hidden enable row level security;
alter table public.academy_riders enable row level security;       alter table public.academy_rider_hidden enable row level security;
alter table public.academy_ovr_history enable row level security;  alter table public.academy_events enable row level security;
revoke all on public.academy_offers, public.academy_offer_hidden, public.academy_riders, public.academy_rider_hidden, public.academy_ovr_history, public.academy_events from public, anon, authenticated;
-- clients may READ their own public rows; nobody can write directly; the hidden tables have no grant and no policy
grant select on public.academy_offers, public.academy_riders, public.academy_ovr_history, public.academy_events to authenticated;
drop policy if exists academy_offers_select_own on public.academy_offers;
create policy academy_offers_select_own on public.academy_offers for select to authenticated using (manager_id = auth.uid());
drop policy if exists academy_riders_select_own on public.academy_riders;
create policy academy_riders_select_own on public.academy_riders for select to authenticated using (manager_id = auth.uid());
drop policy if exists academy_ovr_history_select_own on public.academy_ovr_history;
create policy academy_ovr_history_select_own on public.academy_ovr_history for select to authenticated
  using (exists (select 1 from public.academy_riders r where r.id = rider_id and r.manager_id = auth.uid()));
drop policy if exists academy_events_select_own on public.academy_events;
create policy academy_events_select_own on public.academy_events for select to authenticated using (manager_id = auth.uid());

-- 6. rules as functions --------------------------------------------------------------------------------------------------------------
create or replace function public.academy_kind_for_league(p_league text) returns text language sql immutable as $$
  select case coalesce(p_league, 'rookie') when 'amateur' then 'u23' when 'continental' then 'u19' when 'pro' then 'u19' when 'elite' then 'u19' else null end $$;

-- effective level = min(built, league cap); admins are not limited by the league (same as upgrade_facility)
create or replace function public.academy_effective_level(p_manager uuid) returns int
language sql stable security definer set search_path = public as $$
  select case when exists (select 1 from public.admin_users a where a.user_id = p_manager)
              then least(15, coalesce(f.academy_level, 1))
              else least(coalesce(f.academy_level, 1), public.facility_league_cap(coalesce(p.league, 'rookie'))) end
    from (select 1) x left join public.player_facilities f on f.player_id = p_manager left join public.profiles p on p.id = p_manager $$;
create or replace function public.academy_season_number(p_at timestamptz) returns int language sql stable as $$ select public.season_number_of(public.season_id_at(p_at)) $$;
create or replace function public.academy_age(p_joined_age int, p_joined_season int, p_at timestamptz) returns int language sql stable as $$
  select p_joined_age + greatest(0, public.academy_season_number(p_at) - p_joined_season) $$;
create or replace function public.academy_training_bonus_pct(p_level int) returns int language sql stable security definer set search_path = public as $$
  select coalesce((public.academy_cfg('training_bonus_pct') ->> (greatest(1, least(15, p_level)) - 1))::int, 0) $$;
create or replace function public.academy_reveal_stage(p_accepted_at timestamptz, p_now timestamptz) returns int
language sql stable security definer set search_path = public as $$
  select (case when p_now - p_accepted_at >= make_interval(days => (public.academy_cfg('reveal_days') ->> 'performance')::int) then 1 else 0 end)
       + (case when p_now - p_accepted_at >= make_interval(days => (public.academy_cfg('reveal_days') ->> 'techniqueTactics')::int) then 1 else 0 end)
       + (case when p_now - p_accepted_at >= make_interval(days => (public.academy_cfg('reveal_days') ->> 'development')::int) then 1 else 0 end) $$;
revoke all on function public.academy_kind_for_league(text), public.academy_effective_level(uuid), public.academy_training_bonus_pct(int), public.academy_reveal_stage(timestamptz, timestamptz), public.academy_season_number(timestamptz), public.academy_age(int, int, timestamptz),
  public.academy_rand(), public.academy_gauss(), public.academy_normal(), public.academy_round(float8), public.academy_attr(float8), public.academy_shape_name(int),
  public.academy_shape_strong(text), public.academy_shape_weak(text), public.academy_aptitude_group(int, float8[], float8, jsonb), public.academy_aptitude(int),
  public.academy_candidate_attrs(int, jsonb, float8, float8, float8, jsonb), public.academy_potential(), public.academy_generate_candidate(text) from public, anon, authenticated;

-- 7. client RPCs (security definer; identity only from auth.uid()) -------------------------------------------------------------------
-- weekly offer: idempotent, one per manager and week. Called when the academy page opens; a repeated call returns the same offer.
-- the individual "academy founded" state of a manager (stage 7 of the owner brief 2026-12-01): created here ONLY as an empty placeholder (everybody passes);
-- migration 06 replaces it with the real check. Re-running this file never overwrites the real one.
do $stub06$ begin
  if to_regprocedure('public.academy_require_founded(uuid)') is null then
    execute $f$
      create function public.academy_require_founded(p_manager uuid)
      returns void language plpgsql security definer set search_path = public as $b$
      begin
        return;
      end;
      $b$
    $f$;
    revoke all on function public.academy_require_founded(uuid) from public, anon, authenticated;
  end if;
end $stub06$;

create or replace function public.academy_claim_weekly_offer() returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid(); v_now timestamptz := clock_timestamp(); v_key date; v_league text; v_kind text; v_offer public.academy_offers; v_cand jsonb; v_id uuid;
begin
  if v_uid is null then raise exception 'not_authenticated'; end if;
  if not public.academy_enabled() then raise exception 'academy_disabled'; end if;
  select league into v_league from public.profiles where id = v_uid;
  v_kind := public.academy_kind_for_league(v_league);
  if v_kind is null then raise exception 'academy_not_available_in_league'; end if;
  perform public.academy_require_founded(v_uid);                                     -- no candidates until the manager has founded the academy
  v_key := public.sponsor_week_key(v_now);
  perform pg_advisory_xact_lock(hashtextextended('academy_offer:' || v_uid::text, 0));
  update public.academy_offers set status = 'expired', decided_at = v_now where manager_id = v_uid and status = 'open' and valid_until <= v_now;
  select * into v_offer from public.academy_offers where manager_id = v_uid and week_key = v_key;
  if found then return to_jsonb(v_offer); end if;
  v_cand := public.academy_generate_candidate(v_kind);
  insert into public.academy_offers (manager_id, week_key, kind, first_name, surname, country_iso2, country_name, age, ovr, valid_until)
    values (v_uid, v_key, v_kind, v_cand ->> 'first_name', v_cand ->> 'surname', v_cand ->> 'country_iso2', v_cand ->> 'country_name', (v_cand ->> 'age')::int, (v_cand ->> 'ovr')::int,
            ((v_key + public.academy_cfg('offer_valid_days')::int)::timestamp at time zone 'Europe/Bratislava'))
    on conflict (manager_id, week_key) do nothing returning id into v_id;
  if v_id is null then select * into v_offer from public.academy_offers where manager_id = v_uid and week_key = v_key; return to_jsonb(v_offer); end if;
  insert into public.academy_offer_hidden (offer_id, payload) values (v_id, v_cand - 'first_name' - 'surname');
  insert into public.academy_events (manager_id, offer_id, kind) values (v_uid, v_id, 'offer_created');
  select * into v_offer from public.academy_offers where id = v_id;
  return to_jsonb(v_offer);
end $$;

create or replace function public.academy_accept_offer(p_offer_id uuid) returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid(); v_now timestamptz := clock_timestamp(); o public.academy_offers; v_kind text; v_active int; v_h jsonb; v_rid uuid;
begin
  if v_uid is null then raise exception 'not_authenticated'; end if;
  if not public.academy_enabled() then raise exception 'academy_disabled'; end if;
  perform pg_advisory_xact_lock(hashtextextended('academy_cap:' || v_uid::text, 0));       -- capacity is checked and filled under ONE lock per manager
  select * into o from public.academy_offers where id = p_offer_id and manager_id = v_uid for update;
  if not found then raise exception 'offer_not_found'; end if;
  if o.status <> 'open' then raise exception 'offer_not_open'; end if;
  if o.valid_until <= v_now then update public.academy_offers set status = 'expired', decided_at = v_now where id = o.id; raise exception 'offer_expired'; end if;
  select public.academy_kind_for_league(league) into v_kind from public.profiles where id = v_uid;
  if v_kind is distinct from o.kind then raise exception 'academy_not_available_in_league'; end if;
  perform public.academy_require_founded(v_uid);
  select count(*) into v_active from public.academy_riders where manager_id = v_uid and status = 'active';
  if v_active >= (public.academy_cfg('capacity'))::int then raise exception 'academy_full'; end if;
  select payload into v_h from public.academy_offer_hidden where offer_id = o.id;
  insert into public.academy_riders (manager_id, offer_id, kind, first_name, surname, country_iso2, country_name, joined_age, joined_season, ovr, accepted_at)
    values (v_uid, o.id, o.kind, o.first_name, o.surname, o.country_iso2, o.country_name, o.age, public.academy_season_number(v_now), o.ovr, v_now) returning id into v_rid;
  insert into public.academy_rider_hidden (rider_id, attributes, shape, aptitude, potential, trainability, professionalism, recovery, vitality)
    values (v_rid, v_h -> 'attributes', v_h ->> 'shape', v_h -> 'aptitude', (v_h #>> '{hidden,potential}')::int, (v_h #>> '{hidden,trainability}')::int,
            (v_h #>> '{hidden,professionalism}')::int, (v_h #>> '{hidden,recovery}')::int, (v_h #>> '{hidden,vitality}')::int);
  insert into public.academy_ovr_history (rider_id, at, game_week, ovr, reason) values (v_rid, v_now, public.game_week_index(v_now), o.ovr, 'joined');
  update public.academy_offers set status = 'accepted', decided_at = v_now where id = o.id;
  insert into public.academy_events (manager_id, rider_id, offer_id, kind) values (v_uid, v_rid, o.id, 'offer_accepted');
  return jsonb_build_object('rider_id', v_rid);
end $$;

create or replace function public.academy_reject_offer(p_offer_id uuid) returns void
language plpgsql volatile security definer set search_path = public as $$
declare v_uid uuid := auth.uid(); v_now timestamptz := clock_timestamp(); n int;
begin
  if v_uid is null then raise exception 'not_authenticated'; end if;
  if not public.academy_enabled() then raise exception 'academy_disabled'; end if;
  update public.academy_offers set status = 'rejected', decided_at = v_now where id = p_offer_id and manager_id = v_uid and status = 'open' and valid_until > v_now;
  get diagnostics n = row_count;
  if n = 0 then raise exception 'offer_not_open'; end if;
  insert into public.academy_events (manager_id, offer_id, kind) values (v_uid, p_offer_id, 'offer_rejected');
end $$;

-- releasing a junior frees the slot. No refund and no payment exist yet (finance is not part of this stage).
create or replace function public.academy_release_junior(p_rider_id uuid) returns void
language plpgsql volatile security definer set search_path = public as $$
declare v_uid uuid := auth.uid(); v_now timestamptz := clock_timestamp(); n int;
begin
  if v_uid is null then raise exception 'not_authenticated'; end if;
  if not public.academy_enabled() then raise exception 'academy_disabled'; end if;
  perform pg_advisory_xact_lock(hashtextextended('academy_cap:' || v_uid::text, 0));
  update public.academy_riders set status = 'released', left_at = v_now where id = p_rider_id and manager_id = v_uid and status = 'active';
  get diagnostics n = row_count;
  if n = 0 then raise exception 'junior_not_found'; end if;
  insert into public.academy_events (manager_id, rider_id, kind) values (v_uid, p_rider_id, 'junior_released');
end $$;

-- the page: everything the client may see. True attributes of a group appear ONLY after its real-day threshold; Potential and the other hidden
-- traits never; the development group is an estimate (star band of Potential and a 3-step band of Trainability).
create or replace function public.academy_my_overview() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid(); v_now timestamptz := clock_timestamp(); v_league text; v_kind text; v_built int; v_eff int; v_cap int; v_active int; v_key date; v_offer public.academy_offers;
  v_j jsonb := '[]'::jsonb; r record; v_st int; v_days int; v_attrs jsonb; v_rev jsonb; v_hist jsonb; rd jsonb := public.academy_cfg('reveal_days');
begin
  if v_uid is null then raise exception 'not_authenticated'; end if;
  if not public.academy_enabled() then return jsonb_build_object('enabled', false); end if;
  select league into v_league from public.profiles where id = v_uid;
  v_kind := public.academy_kind_for_league(v_league);
  select coalesce(academy_level, 1) into v_built from public.player_facilities where player_id = v_uid;
  v_built := coalesce(v_built, 1); v_eff := public.academy_effective_level(v_uid); v_cap := public.academy_cfg('capacity')::int;
  select count(*) into v_active from public.academy_riders where manager_id = v_uid and status = 'active';
  v_key := public.sponsor_week_key(v_now);
  select * into v_offer from public.academy_offers where manager_id = v_uid and week_key = v_key and status = 'open' and valid_until > v_now;
  for r in select * from public.academy_riders where manager_id = v_uid and status = 'active' order by accepted_at loop
    v_st := public.academy_reveal_stage(r.accepted_at, v_now); v_days := floor(extract(epoch from (v_now - r.accepted_at)) / 86400)::int;
    select h.attributes into v_attrs from public.academy_rider_hidden h where h.rider_id = r.id;
    v_rev := '{}'::jsonb;
    if v_st >= 1 then v_rev := v_rev || (select coalesce(jsonb_object_agg(k, v_attrs -> k), '{}'::jsonb) from unnest(array['climbing','hills','flat','sprint','timeTrial','endurance','acceleration']) k); end if;
    if v_st >= 2 then v_rev := v_rev || (select coalesce(jsonb_object_agg(k, v_attrs -> k), '{}'::jsonb)
        from unnest(array['descending','bikeHandling','cornering','packRiding','wetHandling','roughSurface','positioning','attackTiming','reaction','energyManagement','breakawaySkill','experience']) k); end if;
    select coalesce(jsonb_agg(jsonb_build_object('at', at, 'ovr', ovr, 'reason', reason) order by id), '[]'::jsonb) into v_hist from public.academy_ovr_history where rider_id = r.id;
    v_j := v_j || jsonb_build_object('id', r.id, 'kind', r.kind, 'first_name', r.first_name, 'surname', r.surname, 'country_iso2', r.country_iso2, 'country_name', r.country_name,
      'age', public.academy_age(r.joined_age, r.joined_season, v_now), 'ovr', r.ovr, 'accepted_at', r.accepted_at, 'days_in_academy', v_days, 'reveal_stage', v_st, 'attributes', v_rev, 'ovr_history', v_hist,
      'reveal_at', jsonb_build_object('performance', r.accepted_at + make_interval(days => (rd ->> 'performance')::int),
                                      'techniqueTactics', r.accepted_at + make_interval(days => (rd ->> 'techniqueTactics')::int),
                                      'development', r.accepted_at + make_interval(days => (rd ->> 'development')::int)),
      'development', case when v_st >= 3 then (select jsonb_build_object('potential_stars', public.potential_to_stars(h.potential),
          'trainability_band', case when h.trainability < 40 then 'low' when h.trainability < 65 then 'medium' else 'high' end)
          from public.academy_rider_hidden h where h.rider_id = r.id) else null end);
  end loop;
  return jsonb_build_object('enabled', true, 'kind', v_kind, 'available', v_kind is not null, 'built_level', v_built, 'effective_level', v_eff,
    'training_bonus_pct', public.academy_training_bonus_pct(v_eff), 'capacity', v_cap, 'occupied', v_active,
    'next_offer_at', ((v_key + 7)::timestamp at time zone 'Europe/Bratislava'), 'offer', case when v_offer.id is null then null else to_jsonb(v_offer) end, 'juniors', v_j);
end $$;

revoke all on function public.academy_claim_weekly_offer(), public.academy_accept_offer(uuid), public.academy_reject_offer(uuid), public.academy_release_junior(uuid), public.academy_my_overview() from public, anon;
grant execute on function public.academy_claim_weekly_offer(), public.academy_accept_offer(uuid), public.academy_reject_offer(uuid), public.academy_release_junior(uuid), public.academy_my_overview() to authenticated;

commit;
