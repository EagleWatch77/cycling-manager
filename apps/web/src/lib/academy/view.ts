/** Pure helpers of the academy page (no I/O): reveal groups, day counts, the OVR history line. */
import { PERFORMANCE_ATTRS, TACTICS_ATTRS, TECHNIQUE_ATTRS, type AcademyJunior } from './model';

export type RevealGroupId = 'performance' | 'techniqueTactics' | 'development';
export interface RevealGroup { id: RevealGroupId; unlocked: boolean; availableAt: string; daysLeft: number }

/** Whole days from `now` until `iso` (0 when it is already past). Rounded UP: "1 day left" until the very moment of the reveal. */
export function daysLeft(iso: string, now: Date): number {
  const ms = new Date(iso).getTime() - now.getTime();
  return ms <= 0 ? 0 : Math.ceil(ms / 86_400_000);
}

export function revealGroups(j: Pick<AcademyJunior, 'reveal_stage' | 'reveal_at'>, now: Date): RevealGroup[] {
  const ids: RevealGroupId[] = ['performance', 'techniqueTactics', 'development'];
  return ids.map((id, i) => ({ id, unlocked: j.reveal_stage > i, availableAt: j.reveal_at[id], daysLeft: j.reveal_stage > i ? 0 : daysLeft(j.reveal_at[id], now) }));
}

/** Attribute keys of a group in display order; only keys that the server actually sent are returned (the client never fills in a missing one). */
export function attributesOf(group: RevealGroupId, attrs: Record<string, number>): { key: string; value: number }[] {
  const order: readonly string[] = group === 'performance' ? PERFORMANCE_ATTRS : group === 'techniqueTactics' ? [...TECHNIQUE_ATTRS, ...TACTICS_ATTRS, 'experience'] : [];
  return order.filter((k) => typeof attrs[k] === 'number').map((k) => ({ key: k, value: attrs[k] }));
}

/** SVG polyline points (0..width, 0..height) for the OVR history; a single value gives a flat line. */
export function sparklinePoints(values: number[], width = 120, height = 28, pad = 2): string {
  if (values.length === 0) return '';
  const min = Math.min(...values), max = Math.max(...values), span = Math.max(1, max - min);
  return values.map((v, i) => {
    const x = values.length === 1 ? width / 2 : pad + (i * (width - 2 * pad)) / (values.length - 1);
    const y = height - pad - ((v - min) / span) * (height - 2 * pad);
    return `${x.toFixed(1)},${y.toFixed(1)}`;
  }).join(' ');
}
