-- ============================================================================
-- LEN PRE TESTOVACÍ PROJEKT. Presunie TVOJ testovací účet do inej ligy (aby si vyskúšal Rookie, Amateur, Continental, zostup...).
-- Uprav DVE hodnoty hneď pod týmto komentárom (e-mail testovacieho účtu a liga) a spusti. Môžeš to spúšťať opakovane.
-- Liga: 'rookie', 'amateur', 'continental', 'pro' alebo 'elite'.
-- Účet sa musí najprv zaregistrovať v testovacej aplikácii a aspoň raz sa v nej prihlásiť.
-- ============================================================================
do $$
declare
  v_email  text := 'SEM-DAJ-EMAIL-TESTOVACIEHO-UCTU@example.com';
  v_league text := 'amateur';
  v_id uuid; v_div uuid;
begin
  select id into v_id from auth.users where lower(email) = lower(v_email);
  if v_id is null then raise exception 'Účet % v testovacej databáze neexistuje. Najprv sa zaregistruj v testovacej aplikácii.', v_email; end if;
  if not exists (select 1 from public.profiles where id = v_id) then raise exception 'Účet nemá profil. Prihlás sa aspoň raz v testovacej aplikácii.'; end if;
  v_div := public.allocate_league_division(v_league);
  insert into public.league_memberships (player_id, division_id, league, joined_season_id)
    values (v_id, v_div, v_league, public.current_season_id())
  on conflict (player_id) do update set division_id = excluded.division_id, league = excluded.league;
end $$;
-- kontrola: čo databáza vidí (liga účtu a typ akadémie, ktorý jej patrí)
select u.email, p.league, public.academy_kind_for_league(p.league) as typ_akademie,
       public.academy_is_founded(u.id) as akademia_zalozena
  from auth.users u join public.profiles p on p.id = u.id order by u.created_at desc limit 10;
