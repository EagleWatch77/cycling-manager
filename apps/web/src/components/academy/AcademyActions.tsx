'use client';

import { useState, useTransition } from 'react';
import { acceptOfferAction, rejectOfferAction, releaseJuniorAction, setSuccessorAction, clearSuccessorAction } from '@/app/academy/actions';
import type { AcademyErrorCode } from '@/lib/academy/model';

export interface ActionLabels {
  accept: string; reject: string; release: string; confirm: string; cancel: string; working: string;
  rejectTitle: string; rejectText: string; releaseTitle: string; releaseText: string; fullHint: string;
  setSuccessor: string; clearSuccessor: string; successorSetTitle: string; successorSetText: string; successorReplaceText: string; successorClearTitle: string; successorClearText: string;
  errors: Record<'full' | 'expired' | 'notOpen' | 'notAvailable' | 'generic', string>;
}
function errorText(code: AcademyErrorCode, l: ActionLabels): string {
  switch (code) {
    case 'academy_full': return l.errors.full;
    case 'offer_expired': return l.errors.expired;
    case 'offer_not_open': case 'offer_not_found': return l.errors.notOpen;
    case 'academy_not_available_in_league': return l.errors.notAvailable;
    default: return l.errors.generic;
  }
}

/** Small confirmation dialog shared by the destructive actions (same look as the facility upgrade dialog). */
function Confirm({ title, text, labels, pending, error, onCancel, onConfirm }: {
  title: string; text: string; labels: ActionLabels; pending: boolean; error: string | null; onCancel: () => void; onConfirm: () => void;
}) {
  return (
    <div className="fixed inset-0 z-50 flex items-center justify-center bg-navy/40 p-4" onClick={() => !pending && onCancel()}>
      <div role="dialog" aria-modal="true" className="w-full max-w-sm rounded-card border border-line bg-card p-5 shadow-card" onClick={(e) => e.stopPropagation()}>
        <p className="text-sm font-bold text-navy">{title}</p>
        <p className="mt-2 text-xs text-navy-soft">{text}</p>
        {error && <p role="alert" className="mt-2 text-xs font-semibold text-danger">{error}</p>}
        <div className="mt-4 flex gap-2">
          <button type="button" disabled={pending} onClick={onCancel}
            className="flex-1 rounded-lg border border-line py-2 text-xs font-semibold text-navy-soft transition-colors hover:bg-surface disabled:opacity-50">{labels.cancel}</button>
          <button type="button" disabled={pending} onClick={onConfirm}
            className="flex-1 rounded-lg bg-teal py-2 text-xs font-semibold text-white transition-colors hover:bg-teal-dark disabled:opacity-50">{pending ? labels.working : labels.confirm}</button>
        </div>
      </div>
    </div>
  );
}

/** Accept / reject of the weekly candidate. `full` disables accepting and shows why; `demo` disables everything (sample data). */
export function OfferActions({ offerId, name, full, demo, labels }: { offerId: string; name: string; full: boolean; demo: boolean; labels: ActionLabels }) {
  const [open, setOpen] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [pending, start] = useTransition();
  const run = (fn: () => ReturnType<typeof acceptOfferAction>, closeOnOk: boolean) => {
    setError(null);
    start(async () => {
      const r = await fn();
      if (r.ok) { if (closeOnOk) setOpen(false); } else { setError(errorText(r.code, labels)); }
    });
  };
  return (
    <div className="space-y-2">
      <div className="flex flex-wrap gap-2">
        <button type="button" disabled={full || demo || pending} onClick={() => run(() => acceptOfferAction(offerId), false)}
          className="min-w-[8rem] flex-1 rounded-lg bg-teal py-2 text-xs font-semibold text-white transition-colors hover:bg-teal-dark disabled:cursor-not-allowed disabled:bg-line disabled:text-navy-muted">
          {pending && !open ? labels.working : labels.accept}
        </button>
        <button type="button" disabled={demo || pending} onClick={() => { setError(null); setOpen(true); }}
          className="rounded-lg border border-line px-4 py-2 text-xs font-semibold text-navy-soft transition-colors hover:bg-surface disabled:opacity-50">{labels.reject}</button>
      </div>
      {full && <p className="text-2xs font-semibold text-warn">{labels.fullHint}</p>}
      {error && !open && <p role="alert" className="text-2xs font-semibold text-danger">{error}</p>}
      {open && (
        <Confirm title={labels.rejectTitle} text={labels.rejectText.replace('{name}', name)} labels={labels} pending={pending} error={error}
          onCancel={() => setOpen(false)} onConfirm={() => run(() => rejectOfferAction(offerId), true)} />
      )}
    </div>
  );
}

/** Release of a junior (frees the slot). Always asks first. */
export function ReleaseButton({ riderId, name, demo, labels }: { riderId: string; name: string; demo: boolean; labels: ActionLabels }) {
  const [open, setOpen] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [pending, start] = useTransition();
  const confirm = () => {
    setError(null);
    start(async () => {
      const r = await releaseJuniorAction(riderId);
      if (r.ok) setOpen(false); else setError(errorText(r.code, labels));
    });
  };
  return (
    <>
      <button type="button" disabled={demo} onClick={() => { setError(null); setOpen(true); }}
        className="rounded-lg border border-line px-3 py-1.5 text-2xs font-semibold text-navy-soft transition-colors hover:border-danger hover:text-danger disabled:opacity-50">{labels.release}</button>
      {open && <Confirm title={labels.releaseTitle} text={labels.releaseText.replace('{name}', name)} labels={labels} pending={pending} error={error} onCancel={() => setOpen(false)} onConfirm={confirm} />}
    </>
  );
}

/** Plan / cancel the successor. Always asks first (cancelling or replacing may send an over-limit junior away at once). */
export function SuccessorButton({ riderId, name, isSuccessor, hasOther, demo, labels }: { riderId: string; name: string; isSuccessor: boolean; hasOther: boolean; demo: boolean; labels: ActionLabels }) {
  const [open, setOpen] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [pending, start] = useTransition();
  const confirm = () => {
    setError(null);
    start(async () => {
      const r = await (isSuccessor ? clearSuccessorAction() : setSuccessorAction(riderId));
      if (r.ok) setOpen(false); else setError(errorText(r.code, labels));
    });
  };
  const title = isSuccessor ? labels.successorClearTitle : labels.successorSetTitle;
  const text = isSuccessor ? labels.successorClearText.replace('{name}', name) : labels.successorSetText.replace('{name}', name) + (hasOther ? labels.successorReplaceText : '');
  return (
    <>
      <button type="button" disabled={demo} onClick={() => { setError(null); setOpen(true); }}
        className="rounded-lg border border-line px-3 py-1.5 text-2xs font-semibold text-navy-soft transition-colors hover:border-teal hover:text-teal-dark disabled:opacity-50">{isSuccessor ? labels.clearSuccessor : labels.setSuccessor}</button>
      {open && <Confirm title={title} text={text} labels={labels} pending={pending} error={error} onCancel={() => setOpen(false)} onConfirm={confirm} />}
    </>
  );
}
