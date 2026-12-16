-- ============================================================================
-- LEN PRE TESTOVACÍ PROJEKT (nový Supabase projekt "cycling-manager-test"). NIKDY nespúšťaj na ostrej databáze.
-- Zapne vypínač personálu (staff_settings.enabled). Je NEZÁVISLÝ od vypínača akadémie: personál funguje aj pri vypnutej akadémii a v Rookie.
-- Platy sú len predbežné a zobrazujú sa: z účtu klubu sa nič nestrháva. Bonusy sú neutrálne.
-- ============================================================================
update public.staff_settings set enabled = true;
select public.staff_enabled() as personal_zapnuty, public.academy_enabled() as akademia_zapnuta;
