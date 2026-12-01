-- ============================================================================
-- LEN PRE TESTOVACÍ PROJEKT (nový Supabase projekt "cycling-manager-test"). NIKDY nespúšťaj na ostrej databáze.
-- 1) Kalendár V2 (Tour v týždňoch 2, 4, 6, 8, 10), ktorý akadémia predpokladá.
-- 2) Zapne vypínač akadémie (v testovacom projekte je to bezpečné: hráčmi sú len tvoje testovacie účty).
-- Ekonomika sa NEMENÍ: vylepšovanie zázemia ostáva zamknuté.
-- ============================================================================
select public.activate_game_calendar_v2(true);
update public.academy_settings set enabled = true;
select public.academy_enabled() as akademia_zapnuta, public.game_calendar_v2_active() as kalendar_v2;
