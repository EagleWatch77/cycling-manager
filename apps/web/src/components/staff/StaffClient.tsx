'use client';

import { createContext, useContext, useEffect, useState, useTransition, type ReactNode } from 'react';
import { ackStaffEventsAction, dismissStaffAction, hireStaffAction } from '@/app/staff/actions';
import type { StaffActionResult } from '@/lib/staff/model';
import { Icon } from '@/components/ui/Icon';
import { ProgressBar } from '@/components/ui/ProgressBar';

/**
 * Client parts of the Staff page: the two tabs, the profession picker of the market, the hire / swap / dismiss dialogs and the notice button.
 * Every rule (league, one use of an offer, one employee per profession, expiry, who owns what) is checked by the database; this file only calls it
 * and sends nothing but an offer id or a member id. All texts and money values arrive ready from the server (no formatting, no secrets here).
 */
type Tab = 'mine' | 'market';
interface Ui { tab: Tab; setTab: (t: Tab) => void; profession: string; setProfession: (p: string) => void }
const UiContext = createContext<Ui | null>(null);
const useUi = (): Ui => { const u = useContext(UiContext); if (!u) throw new Error('StaffUi missing'); return u; };

export function StaffUi({ initialTab, initialProfession, children }: { initialTab: Tab; initialProfession: string; children: ReactNode }) {
  const [tab, setTab] = useState<Tab>(initialTab);
  const [profession, setProfession] = useState(initialProfession);
  return <UiContext.Provider value={{ tab, setTab, profession, setProfession }}>{children}</UiContext.Provider>;
}

export function StaffTabs({ labels, ariaLabel, mine, market }: { labels: { mine: string; market: string }; ariaLabel: string; mine: ReactNode; market: ReactNode }) {
  const { tab, setTab } = useUi();
  const item = (id: Tab, label: string) => (
    <button key={id} type="button" role="tab" id={`staff-tab-${id}`} aria-selected={tab === id} aria-controls={`staff-panel-${id}`} onClick={() => setTab(id)}
      className={`min-w-0 flex-1 truncate rounded-md px-4 py-1.5 text-xs font-semibold transition-colors focus-visible:outline focus-visible:outline-2 focus-visible:outline-teal sm:flex-none sm:px-5 ${tab === id ? 'bg-teal text-white' : 'text-navy-soft hover:bg-teal-rail hover:text-navy'}`}>
      {label}
    </button>
  );
  return (
    <div className="space-y-3">
      <div role="tablist" aria-label={ariaLabel} className="inline-flex w-full gap-0.5 rounded-lg border border-line bg-surface p-0.5 sm:w-auto">
        {item('mine', labels.mine)}{item('market', labels.market)}
      </div>
      <div role="tabpanel" id="staff-panel-mine" aria-labelledby="staff-tab-mine" hidden={tab !== 'mine'}>{mine}</div>
      <div role="tabpanel" id="staff-panel-market" aria-labelledby="staff-tab-market" hidden={tab !== 'market'}>{market}</div>
    </div>
  );
}

/** Profession pills of the market; the panel of the selected profession is shown (all panels are rendered on the server). */
export function ProfessionPicker({ items, panels, ariaLabel }: { items: { id: string; label: string; icon: string }[]; panels: Record<string, ReactNode>; ariaLabel: string }) {
  const { profession, setProfession } = useUi();
  const current = items.some((i) => i.id === profession) ? profession : items[0]?.id;
  return (
    <div className="space-y-3">
      <div role="tablist" aria-label={ariaLabel} className="flex flex-wrap gap-1.5">
        {items.map((i) => (
          <button key={i.id} type="button" role="tab" aria-selected={current === i.id} onClick={() => setProfession(i.id)}
            className={`inline-flex items-center gap-1.5 rounded-full border px-3 py-1.5 text-xs font-semibold transition-colors focus-visible:outline focus-visible:outline-2 focus-visible:outline-teal ${current === i.id ? 'border-teal bg-teal text-white' : 'border-line bg-card text-navy-soft hover:border-teal hover:text-teal'}`}>
            <Icon name={i.icon} className="h-3.5 w-3.5" />{i.label}
          </button>
        ))}
      </div>
      {items.map((i) => <div key={i.id} role="tabpanel" hidden={current !== i.id}>{panels[i.id]}</div>)}
    </div>
  );
}

/** "Najať zamestnanca" on an empty card: jumps to the market of that profession. */
export function GoMarket({ profession, label }: { profession: string; label: string }) {
  const { setTab, setProfession } = useUi();
  return (
    <button type="button" onClick={() => { setProfession(profession); setTab('market'); }}
      className="inline-flex items-center justify-center rounded-lg bg-teal px-4 py-2 text-sm font-semibold text-white transition-colors hover:bg-teal-dark focus-visible:outline focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-teal">
      {label}
    </button>
  );
}

function Dialog({ titleId, title, onClose, children }: { titleId: string; title: string; onClose: () => void; children: ReactNode }) {
  useEffect(() => { const h = (e: KeyboardEvent) => { if (e.key === 'Escape') onClose(); }; window.addEventListener('keydown', h); return () => window.removeEventListener('keydown', h); }, [onClose]);
  return (
    <div className="fixed inset-0 z-50 flex items-end justify-center bg-navy/40 p-3 sm:items-center">
      <div role="dialog" aria-modal="true" aria-labelledby={titleId} className="max-h-[92vh] w-full max-w-md overflow-y-auto rounded-card border border-line bg-card p-5 shadow-card">
        <h2 id={titleId} className="text-base font-bold text-navy">{title}</h2>
        {children}
      </div>
    </div>
  );
}

export interface PersonLine { name: string; experience: number; salary: string }
export interface DialogLabels {
  cancel: string; working: string; errors: Record<string, string>;   // plain data only: Client Components cannot receive functions
  name: string; experience: string; salary: string; current: string; next: string; diffLabel: string;
}

function useAction(demo: boolean, labels: DialogLabels) {
  const [pending, start] = useTransition();
  const [error, setError] = useState<string | null>(null);
  const run = (fn: () => Promise<StaffActionResult>) => {
    if (demo) { setError(null); return; }
    setError(null);
    start(async () => { const r = await fn(); if (r.ok) window.location.reload(); else setError(labels.errors[r.code] ?? labels.errors.unknown); });
  };
  return { pending, error, run };
}

const Buttons = ({ cancel, confirm, pending, onCancel, onConfirm, danger = false }: { cancel: string; confirm: string; pending: boolean; onCancel: () => void; onConfirm: () => void; danger?: boolean }) => (
  <div className="mt-4 flex flex-col-reverse gap-2 sm:flex-row sm:justify-end">
    <button type="button" autoFocus onClick={onCancel} disabled={pending} className="rounded-lg border border-line bg-card px-4 py-2 text-sm font-semibold text-navy hover:border-teal hover:text-teal focus-visible:outline focus-visible:outline-2 focus-visible:outline-teal">{cancel}</button>
    <button type="button" onClick={onConfirm} disabled={pending} className={`rounded-lg px-4 py-2 text-sm font-semibold text-white focus-visible:outline focus-visible:outline-2 focus-visible:outline-offset-2 ${danger ? 'bg-danger hover:opacity-90 focus-visible:outline-danger' : 'bg-teal hover:bg-teal-dark focus-visible:outline-teal'}`}>{confirm}</button>
  </div>
);

const Pbar = ({ v }: { v: number }) => (<div className="flex items-center gap-2"><span className="w-9 shrink-0 text-xs font-bold text-navy">{v} %</span><ProgressBar value={v} /></div>);

/** Hire (empty profession) or direct swap (occupied). The swap shows both people, the weekly cost difference and the final-departure warning. */
export function HireControl({ offerId, mode, next, current, diff, labels, texts, demo = false, defaultOpen = false }: {
  offerId: string; mode: 'hire' | 'swap'; next: PersonLine; current?: PersonLine; diff?: string; labels: DialogLabels;
  texts: { button: string; title: string; text: string; confirm: string; warning?: string }; demo?: boolean; defaultOpen?: boolean;
}) {
  const [open, setOpen] = useState(defaultOpen);
  const { pending, error, run } = useAction(demo, labels);
  const id = `staff-hire-${offerId}`;
  return (
    <>
      <button type="button" onClick={() => setOpen(true)}
        className={`inline-flex w-full items-center justify-center rounded-lg px-4 py-2 text-sm font-semibold transition-colors focus-visible:outline focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-teal ${mode === 'hire' ? 'bg-teal text-white hover:bg-teal-dark' : 'border border-line bg-card text-navy hover:border-teal hover:text-teal'}`}>
        {texts.button}
      </button>
      {open && (
        <Dialog titleId={id} title={texts.title} onClose={() => !pending && setOpen(false)}>
          <p className="mt-2 text-sm text-navy-soft">{texts.text}</p>
          {mode === 'swap' && current ? (
            <div className="mt-3 overflow-hidden rounded-lg border border-line text-xs">
              <div className="grid grid-cols-[5.5rem_1fr_1fr] bg-surface font-semibold text-navy-muted"><span className="p-2" /><span className="p-2">{labels.current}</span><span className="p-2">{labels.next}</span></div>
              <div className="grid grid-cols-[5.5rem_1fr_1fr] border-t border-line"><span className="p-2 text-navy-muted">{labels.name}</span><span className="p-2 font-semibold text-navy">{current.name}</span><span className="p-2 font-semibold text-navy">{next.name}</span></div>
              <div className="grid grid-cols-[5.5rem_1fr_1fr] border-t border-line"><span className="p-2 text-navy-muted">{labels.experience}</span><span className="p-2"><Pbar v={current.experience} /></span><span className="p-2"><Pbar v={next.experience} /></span></div>
              <div className="grid grid-cols-[5.5rem_1fr_1fr] border-t border-line"><span className="p-2 text-navy-muted">{labels.salary}</span><span className="p-2 text-navy">{current.salary}</span><span className="p-2 text-navy">{next.salary}</span></div>
              <div className="flex items-center justify-between gap-3 border-t border-line bg-surface p-2"><span className="text-navy-muted">{labels.diffLabel}</span><span className="font-bold text-navy">{diff}</span></div>
            </div>
          ) : (
            <div className="mt-3 rounded-lg border border-line bg-surface p-3 text-xs">
              <div className="font-semibold text-navy">{next.name}</div>
              <div className="mt-1.5"><Pbar v={next.experience} /></div>
              <div className="mt-1.5 text-navy-soft">{labels.salary}: {next.salary}</div>
            </div>
          )}
          {texts.warning && <p role="alert" className="mt-3 rounded-lg bg-warn/10 p-2.5 text-xs font-semibold text-warn">{texts.warning}</p>}
          {error && <p role="alert" className="mt-2 text-xs font-semibold text-danger">{error}</p>}
          <Buttons cancel={labels.cancel} confirm={pending ? labels.working : texts.confirm} pending={pending} onCancel={() => setOpen(false)} onConfirm={() => run(() => hireStaffAction(offerId, mode === 'swap'))} />
        </Dialog>
      )}
    </>
  );
}

/** Dismiss: the final-departure warning is shown before the confirmation. */
export function DismissControl({ memberId, person, labels, texts, demo = false, defaultOpen = false }: { memberId: string; person: PersonLine; labels: DialogLabels; texts: { button: string; title: string; text: string; warning: string; confirm: string }; demo?: boolean; defaultOpen?: boolean }) {
  const [open, setOpen] = useState(defaultOpen);
  const { pending, error, run } = useAction(demo, labels);
  const id = `staff-dismiss-${memberId}`;
  return (
    <>
      <button type="button" onClick={() => setOpen(true)}
        className="inline-flex w-full items-center justify-center rounded-lg border border-line bg-card px-4 py-2 text-sm font-semibold text-navy transition-colors hover:border-danger hover:text-danger focus-visible:outline focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-danger">
        {texts.button}
      </button>
      {open && (
        <Dialog titleId={id} title={texts.title} onClose={() => !pending && setOpen(false)}>
          <p className="mt-2 text-sm text-navy-soft">{texts.text}</p>
          <div className="mt-3 rounded-lg border border-line bg-surface p-3 text-xs">
            <div className="font-semibold text-navy">{person.name}</div>
            <div className="mt-1.5"><Pbar v={person.experience} /></div>
            <div className="mt-1.5 text-navy-soft">{labels.salary}: {person.salary}</div>
          </div>
          <p role="alert" className="mt-3 rounded-lg bg-warn/10 p-2.5 text-xs font-semibold text-warn">{texts.warning}</p>
          {error && <p role="alert" className="mt-2 text-xs font-semibold text-danger">{error}</p>}
          <Buttons cancel={labels.cancel} confirm={pending ? labels.working : texts.confirm} pending={pending} onCancel={() => setOpen(false)} onConfirm={() => run(() => dismissStaffAction(memberId))} danger />
        </Dialog>
      )}
    </>
  );
}

/** "Rozumiem" under the forced-departure notice: marks the notices as seen (the server forgets them, they never return). */
export function NoticeAck({ label, demo = false }: { label: string; demo?: boolean }) {
  const [pending, start] = useTransition();
  return (
    <button type="button" disabled={pending} onClick={() => { if (!demo) start(async () => { await ackStaffEventsAction(); window.location.reload(); }); }}
      className="rounded-lg border border-line bg-card px-3 py-1.5 text-xs font-semibold text-navy hover:border-teal hover:text-teal focus-visible:outline focus-visible:outline-2 focus-visible:outline-teal">
      {label}
    </button>
  );
}
