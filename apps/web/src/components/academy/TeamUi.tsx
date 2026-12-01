'use client';

import { useState, useTransition } from 'react';
import { dismissAcademyPromptAction, foundAcademyAction, setTeamAction } from '@/app/academy/actions';
import type { AcademyTeam } from '@/lib/academy/model';

/**
 * Client parts of the team switch: the switcher itself, the one-time unlock window, the founding button in the Facilities and the link back to the
 * main team's Facilities. Every rule (league, flag, idempotency, who may open the academy) is checked by the database; this file only calls it.
 */

/** `[Hlavný tím][Akadémia U23]`: light segmented control, the selected team is clearly marked. Remembers the choice on the server. */
export function TeamSwitcher({ current, academyLabel, mainLabel, ariaLabel, demo = false }: { current: AcademyTeam; academyLabel: string; mainLabel: string; ariaLabel: string; demo?: boolean }) {
  const [pending, start] = useTransition();
  const go = (team: AcademyTeam) => {
    if (team === current || demo) return;
    start(async () => { await setTeamAction(team); window.location.assign(team === 'academy' ? '/academy' : '/dashboard'); });
  };
  const item = (team: AcademyTeam, label: string) => (
    <button key={team} type="button" role="tab" aria-selected={current === team} disabled={pending} onClick={() => go(team)}
      className={`min-w-0 flex-1 truncate rounded-md px-3 py-1.5 text-xs font-semibold transition-colors focus-visible:outline focus-visible:outline-2 focus-visible:outline-teal sm:flex-none sm:px-4 ${current === team ? 'bg-teal text-white' : 'text-navy-soft hover:bg-teal-rail hover:text-navy'}`}>
      {label}
    </button>
  );
  return (
    <div role="tablist" aria-label={ariaLabel} className="inline-flex w-full gap-0.5 rounded-lg border border-line bg-surface p-0.5 sm:w-auto">
      {item('main', mainLabel)}{item('academy', academyLabel)}
    </div>
  );
}

export interface FoundLabels { found: string; later: string; working: string; error: string }

/** One-time window after the first entry to a league with an academy. Both buttons close it for good (founded / postponed). */
export function AcademyUnlockDialog({ title, text, note, labels, demo = false }: { title: string; text: string; note: string; labels: FoundLabels; demo?: boolean }) {
  const [open, setOpen] = useState(true);
  const [error, setError] = useState<string | null>(null);
  const [pending, start] = useTransition();
  if (!open) return null;
  const run = (fn: typeof foundAcademyAction) => {
    if (demo) return;
    setError(null);
    start(async () => { const r = await fn(); if (r.ok) { setOpen(false); window.location.reload(); } else setError(labels.error); });
  };
  return (
    <div className="fixed inset-0 z-[60] flex items-center justify-center bg-navy/40 p-4">
      <div role="dialog" aria-modal="true" aria-labelledby="academy-unlock-title" className="w-full max-w-md rounded-card border border-line bg-card p-5 shadow-card">
        <p id="academy-unlock-title" className="text-base font-bold text-navy">{title}</p>
        <p className="mt-2 text-sm text-navy-soft">{text}</p>
        <p className="mt-2 text-2xs text-navy-muted">{note}</p>
        {error && <p role="alert" className="mt-2 text-xs font-semibold text-danger">{error}</p>}
        <div className="mt-4 flex flex-col gap-2 sm:flex-row">
          <button type="button" disabled={pending} onClick={() => run(foundAcademyAction)}
            className="flex-1 rounded-lg bg-teal py-2.5 text-sm font-semibold text-white transition-colors hover:bg-teal-dark disabled:opacity-50">{pending ? labels.working : labels.found}</button>
          <button type="button" disabled={pending} onClick={() => run(dismissAcademyPromptAction)}
            className="flex-1 rounded-lg border border-line py-2.5 text-sm font-semibold text-navy-soft transition-colors hover:bg-surface disabled:opacity-50">{labels.later}</button>
        </div>
      </div>
    </div>
  );
}

/** Founding from the main team's Facilities (the way back after "Možno neskôr"). */
export function FoundAcademyButton({ label, working, error: errorText }: { label: string; working: string; error: string }) {
  const [error, setError] = useState<string | null>(null);
  const [pending, start] = useTransition();
  return (
    <div className="space-y-1.5">
      <button type="button" disabled={pending} onClick={() => { setError(null); start(async () => { const r = await foundAcademyAction(); if (r.ok) window.location.reload(); else setError(errorText); }); }}
        className="w-full rounded-lg bg-teal py-2 text-xs font-semibold text-white transition-colors hover:bg-teal-dark disabled:opacity-50">{pending ? working : label}</button>
      {error && <p role="alert" className="text-2xs font-semibold text-danger">{error}</p>}
    </div>
  );
}

/** "Prejsť do zázemia hlavného tímu": switches to the main team and opens its Facilities (levels are managed only there). */
export function GoMainFacilities({ label, demo = false }: { label: string; demo?: boolean }) {
  const [pending, start] = useTransition();
  return (
    <button type="button" disabled={pending || demo} onClick={() => start(async () => { await setTeamAction('main'); window.location.assign('/facilities'); })}
      className="rounded-lg border border-line bg-card px-3 py-2 text-xs font-semibold text-navy transition-colors hover:border-teal hover:text-teal disabled:opacity-50">{label}</button>
  );
}
