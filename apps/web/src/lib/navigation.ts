import type { LeagueId } from './leagues';

export type NavItemId =
  | 'home' | 'rider' | 'races' | 'calendar' | 'rankings'
  | 'team' | 'scouting' | 'transfers' | 'staff' | 'finance' | 'sponsors' | 'facilities' | 'settings'
  | 'academyHome' | 'academyJuniors' | 'academyRaces' | 'academyCalendar' | 'academyTalents';

export interface NavItem {
  id: NavItemId;
  href: string;
  labelKey: string;
  icon: string;
  /** Leagues in which this section is available. Omitted means all leagues. */
  availableIn?: readonly LeagueId[];
}

const TEAM_LEAGUES = ['amateur', 'continental', 'pro', 'elite'] as const;

/**
 * Data-driven navigation so sections can be hidden or disabled per league or
 * per feature flag without touching the sidebar component.
 *
 * Rookie has no team system, so team-era sections are simply not available yet.
 */
export const PRIMARY_NAV: readonly NavItem[] = [
  { id: 'home', href: '/dashboard', labelKey: 'nav.home', icon: 'home' },
  { id: 'rider', href: '/rider', labelKey: 'nav.rider', icon: 'rider' },
  { id: 'races', href: '/races', labelKey: 'nav.races', icon: 'flag' },
  { id: 'calendar', href: '/calendar', labelKey: 'nav.calendar', icon: 'calendar' },
  { id: 'rankings', href: '/rankings', labelKey: 'nav.rankings', icon: 'trophy' },
];

export const SECONDARY_NAV: readonly NavItem[] = [
  { id: 'team', href: '/team', labelKey: 'nav.team', icon: 'team', availableIn: TEAM_LEAGUES },
  { id: 'scouting', href: '/scouting', labelKey: 'nav.scouting', icon: 'search', availableIn: TEAM_LEAGUES },
  // Trh jazdcov (Transfer Market) — unlike the other team-era sections,
  // this is available from Rookie onward: a market to browse/sign riders
  // makes sense even before a player has a multi-rider team, and Rookie is
  // currently the only functional league, so gating this to TEAM_LEAGUES
  // would make the whole feature unreachable for every real player today.
  { id: 'transfers', href: '/transfers', labelKey: 'nav.transfers', icon: 'cart' },
  { id: 'staff', href: '/staff', labelKey: 'nav.staff', icon: 'staff', availableIn: TEAM_LEAGUES },
  { id: 'finance', href: '/finance', labelKey: 'nav.finance', icon: 'coin', availableIn: TEAM_LEAGUES },
  // Sponzori: available in every league (Rookie has 1 main + 1 secondary slot); sits directly under Financie.
  { id: 'sponsors', href: '/sponsors', labelKey: 'nav.sponsors', icon: 'crown' },
  { id: 'facilities', href: '/facilities', labelKey: 'nav.facilities', icon: 'building', availableIn: TEAM_LEAGUES },
];

/**
 * Menu of the youth academy team (team switcher). Same visual style as the main menu; ONLY these items: no Financie, Personál, Sponzori, Skauting, Trh or Zázemie
 * (shared systems are managed through the main team). Rebríčky and Absolventi are NOT listed: they have no function yet and a dead link must not be shown.
 */
export const ACADEMY_NAV_RACES: readonly NavItem[] = [
  { id: 'academyHome', href: '/academy', labelKey: 'nav.home', icon: 'home' },
  { id: 'academyJuniors', href: '/academy/juniors', labelKey: 'nav.academyJuniors', icon: 'rider' },
  { id: 'academyRaces', href: '/academy/races', labelKey: 'nav.races', icon: 'flag' },
  { id: 'academyCalendar', href: '/academy/calendar', labelKey: 'nav.calendar', icon: 'calendar' },
];
export const ACADEMY_NAV_GROUP: readonly NavItem[] = [
  { id: 'academyTalents', href: '/academy/talents', labelKey: 'nav.academyTalents', icon: 'sprout' },
];

export const SETTINGS_NAV: NavItem =
  { id: 'settings', href: '/settings', labelKey: 'nav.settings', icon: 'cog' };

/**
 * Development-phase switch: while every Team & Career screen is being built
 * out and aligned (see the chat report), all of them stay reachable
 * regardless of league — no "čoskoro" badge, no page deleted or hidden.
 * `availableIn` on each NavItem is left completely intact so real
 * progression/unlock rules can be turned on later by flipping this one
 * constant back to `false` (or removing it) — nothing else needs to change.
 * This only affects sidebar *visibility*; it is not a security boundary; each
 * page still enforces its own auth/RLS independently of nav state.
 */
const DEV_UNLOCK_ALL_SECTIONS = true;

export function isAvailable(item: NavItem, league: LeagueId): boolean {
  if (DEV_UNLOCK_ALL_SECTIONS) return true;
  return !item.availableIn || item.availableIn.includes(league);
}
