'use client';

import { useEffect, useState, useTransition } from 'react';
import { upgradeFacilityAction } from '@/app/facilities/actions';
import { SectionCard } from '@/components/ui/SectionCard';
import type { FacilityId } from '@/lib/facilities/config';

/** Jeden riadok účinku. `status` chýba pri informačných riadkoch (napr. limit Tímového centra). Texty sú hotové (i18n + formát robí server). */
export interface EffectRowView {
  label: string;
  value: string;
  /** Hodnota po najbližšom dostupnom vylepšení; null = ďalšie vylepšenie nie je dostupné, nezobrazuje sa. */
  nextValue: string | null;
  status?: 'active' | 'planned';
}

export type UpgradeView =
  | { state: 'available'; from: number; to: number }
  | { state: 'leagueMax' }
  | { state: 'blocked'; from: number; to: number; reason: string };

export interface FacilityPanelLabels {
  level: string;            // "Úroveň {level}/{max}"
  builtNote: string | null;
  effects: string;
  afterUpgrade: string;
  planned: string;
  active: string;
  plannedNote: string | null;
  upgradeCta: string;
  leagueMax: string;
  operatingCost: string | null;
  confirmTitle: string;
  levelTransition: string;
  compare: string;
  now: string;
  next: string;
  priceLabel: string;
  operatingCostChangeLabel: string;
  cancel: string;
  confirm: string;
  working: string;
  error: string;
  devBadge: string | null;
}

export interface FacilityPanelProps {
  id: FacilityId;
  icon: string;
  name: string;
  description: string;
  effective: number;
  segments: number;
  /** "V hre dnes: …" (kvalitatívny text existujúceho funkčného účinku) alebo null. */
  todayLine: string | null;
  effects: EffectRowView[];
  /** Doplňujúce riadky pod účinkami (napr. sprievodné vozidlo, počet juniorov). */
  notes: string[];
  upgrade: UpgradeView;
  /** Cena vylepšenia — kým ekonomika nie je definovaná, je vždy null (nič sa nevymýšľa). */
  price: string | null;
  /** Zmena týždenných prevádzkových nákladov — null kým nie je definovaná. */
  operatingCostChange: string | null;
  labels: FacilityPanelLabels;
  wide?: boolean;
}

/**
 * Panel jednej budovy (Zázemie v0.2.12): biela karta so svetlotyrkysovým záhlavím ako na Domove (SectionCard tone="tint"), bez obrázkov.
 * Všetky pravidlá vylepšenia (liga, limit Tímového centra, ekonomika, admin) overuje databázová funkcia upgrade_facility(); komponent iba
 * zobrazuje predpripravený stav a pri odoslaní blokuje dvojklik.
 */
export function FacilityPanel(p: FacilityPanelProps) {
  const { labels: L } = p;
  const [open, setOpen] = useState(false);
  const [err, setErr] = useState(false);
  const [pending, start] = useTransition();

  useEffect(() => {
    if (!open) return;
    const onKey = (e: KeyboardEvent) => { if (e.key === 'Escape' && !pending) setOpen(false); };
    window.addEventListener('keydown', onKey);
    return () => window.removeEventListener('keydown', onKey);
  }, [open, pending]);

  const confirm = () => {
    setErr(false);
    start(async () => {
      const r = await upgradeFacilityAction(p.id);
      if (r.ok) setOpen(false); else setErr(true);
    });
  };

  const hasPlanned = p.effects.some((e) => e.status === 'planned');
  const canOpen = p.upgrade.state === 'available';
  const titleId = `fac-modal-${p.id}`;

  return (
    <SectionCard icon={p.icon} tone="tint" title={p.name} className={`min-w-0 ${p.wide ? 'lg:col-span-3' : ''}`}
      action={L.devBadge ? <span className="rounded bg-line px-1.5 py-0.5 text-2xs font-semibold text-navy-soft">{L.devBadge}</span> : undefined}>
      <div className={`flex min-w-0 flex-col gap-3 p-3.5 ${p.wide ? 'lg:flex-row lg:gap-6' : ''}`}>
        <div className={`min-w-0 space-y-2 ${p.wide ? 'lg:w-1/3' : ''}`}>
          <div className="flex items-baseline justify-between gap-2">
            <p className="text-xs font-bold text-navy">{L.level}</p>
          </div>
          <div className="flex items-center gap-0.5" role="img" aria-label={L.level}>
            {Array.from({ length: p.segments }, (_, i) => (
              <span key={i} className={`h-2 flex-1 rounded-full ${i < p.effective ? 'bg-teal' : 'bg-line'}`} />
            ))}
          </div>
          {L.builtNote && <p className="text-2xs italic leading-snug text-navy-muted">{L.builtNote}</p>}
          <p className="text-2xs leading-snug text-navy-soft">{p.description}</p>
          {L.operatingCost && <p className="text-2xs text-navy-soft">{L.operatingCost}</p>}
        </div>

        <div className={`min-w-0 flex-1 space-y-2 ${p.wide ? 'lg:border-l lg:border-line lg:pl-6' : ''}`}>
          {p.todayLine && <p className="text-2xs text-navy-muted">{p.todayLine}</p>}
          {p.effects.length > 0 && (
            <div className="rounded-lg bg-surface px-2.5 py-2">
              <div className="flex items-center justify-between gap-2">
                <p className="text-2xs font-bold uppercase tracking-wide text-navy-muted">{L.effects}</p>
                {p.effects.some((e) => e.nextValue) && <p className="text-2xs font-bold uppercase tracking-wide text-navy-muted">{L.afterUpgrade}</p>}
              </div>
              <ul className="mt-1 divide-y divide-line">
                {p.effects.map((e) => (
                  <li key={e.label} className="flex flex-wrap items-baseline justify-between gap-x-3 gap-y-0.5 py-1">
                    <span className="min-w-0 flex-1 text-xs text-navy-soft">
                      {e.label}
                      {e.status === 'planned' && <span className="ml-1.5 rounded bg-teal-light px-1 py-px align-middle text-2xs font-semibold text-teal-dark">{L.planned}</span>}
                    </span>
                    <span className="whitespace-nowrap text-xs font-bold text-teal">
                      {e.value}
                      {e.nextValue && <span className="font-semibold text-navy-soft"> → <span className="text-teal-dark">{e.nextValue}</span></span>}
                    </span>
                  </li>
                ))}
              </ul>
              {hasPlanned && L.plannedNote && <p className="mt-1 text-2xs italic leading-snug text-navy-muted">{L.plannedNote}</p>}
            </div>
          )}
          {p.notes.map((n) => <p key={n} className="text-2xs leading-snug text-navy-soft">{n}</p>)}
        </div>

        <div className={`flex min-w-0 flex-col justify-end gap-1 ${p.wide ? 'lg:w-56 lg:shrink-0' : ''}`}>
          {p.upgrade.state === 'leagueMax' ? (
            <span className="block rounded-lg bg-teal-light py-1.5 text-center text-2xs font-bold text-teal-dark">{L.leagueMax}</span>
          ) : (
            <>
              <button type="button" disabled={!canOpen} onClick={() => setOpen(true)}
                className={canOpen
                  ? 'w-full rounded-lg bg-teal py-1.5 text-xs font-semibold text-white transition-colors hover:bg-teal-dark focus-visible:outline focus-visible:outline-2 focus-visible:outline-teal'
                  : 'w-full cursor-not-allowed rounded-lg bg-line py-1.5 text-xs font-semibold text-navy-muted'}>
                {L.upgradeCta}
              </button>
              {p.upgrade.state === 'blocked' && <p className="text-2xs leading-snug text-navy-soft">{p.upgrade.reason}</p>}
            </>
          )}
        </div>
      </div>

      {open && p.upgrade.state === 'available' && (
        <div className="fixed inset-0 z-50 flex items-center justify-center bg-navy/40 p-4" onClick={() => !pending && setOpen(false)}>
          <div role="dialog" aria-modal="true" aria-labelledby={titleId} className="w-full max-w-md rounded-card border border-line bg-card shadow-card" onClick={(e) => e.stopPropagation()}>
            <div className="rounded-t-card border-b border-teal-light bg-teal-rail px-4 py-2.5">
              <p id={titleId} className="text-sm font-bold text-navy">{L.confirmTitle}</p>
            </div>
            <div className="space-y-3 p-4">
              <p className="text-xs font-semibold text-teal-dark">{L.levelTransition}</p>
              {p.effects.length > 0 && (
                <div>
                  <p className="text-2xs font-bold uppercase tracking-wide text-navy-muted">{L.compare}</p>
                  <table className="mt-1 w-full text-xs">
                    <thead>
                      <tr className="text-2xs text-navy-muted"><th className="py-0.5 text-left font-semibold" /><th className="py-0.5 pl-2 text-right font-semibold">{L.now}</th><th className="py-0.5 pl-2 text-right font-semibold">{L.next}</th></tr>
                    </thead>
                    <tbody className="divide-y divide-line">
                      {p.effects.map((e) => (
                        <tr key={e.label}>
                          <td className="py-1 text-navy-soft">{e.label}</td>
                          <td className="whitespace-nowrap py-1 pl-2 text-right font-semibold text-navy">{e.value}</td>
                          <td className="whitespace-nowrap py-1 pl-2 text-right font-bold text-teal">{e.nextValue ?? e.value}</td>
                        </tr>
                      ))}
                    </tbody>
                  </table>
                  {hasPlanned && L.plannedNote && <p className="mt-1 text-2xs italic leading-snug text-navy-muted">{L.plannedNote}</p>}
                </div>
              )}
              {p.price && <p className="text-xs text-navy-soft"><span className="font-semibold text-navy">{L.priceLabel}:</span> {p.price}</p>}
              {p.operatingCostChange && <p className="text-xs text-navy-soft"><span className="font-semibold text-navy">{L.operatingCostChangeLabel}:</span> {p.operatingCostChange}</p>}
              {err && <p className="text-xs font-semibold text-danger">{L.error}</p>}
              <div className="flex gap-2 pt-1">
                <button type="button" disabled={pending} onClick={() => setOpen(false)}
                  className="flex-1 rounded-lg border border-line py-2 text-xs font-semibold text-navy-soft transition-colors hover:bg-surface disabled:opacity-50">{L.cancel}</button>
                <button type="button" disabled={pending} onClick={confirm}
                  className="flex-1 rounded-lg bg-teal py-2 text-xs font-semibold text-white transition-colors hover:bg-teal-dark disabled:opacity-50">{pending ? L.working : L.confirm}</button>
              </div>
            </div>
          </div>
        </div>
      )}
    </SectionCard>
  );
}
