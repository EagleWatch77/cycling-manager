'use client';

import { useState, type ReactNode } from 'react';

/**
 * Mobile menu: below the md breakpoint the left rail is hidden and opens as a drawer from this bar (the rail itself is passed in as children,
 * rendered on the server). From md up this bar does not exist and nothing about the desktop layout changes.
 */
export function MobileNavDrawer({ openLabel, closeLabel, title, children }: { openLabel: string; closeLabel: string; title: string; children: ReactNode }) {
  const [open, setOpen] = useState(false);
  return (
    <div className="md:hidden">
      <div className="sticky top-0 z-30 flex items-center gap-2 border-b border-line bg-card px-3 py-2">
        <button type="button" aria-label={openLabel} aria-expanded={open} onClick={() => setOpen(true)}
          className="flex h-9 w-9 items-center justify-center rounded-lg border border-line text-navy transition-colors hover:bg-teal-rail">
          <svg viewBox="0 0 24 24" className="h-5 w-5" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round"><path d="M4 7h16M4 12h16M4 17h16" /></svg>
        </button>
        <span className="truncate text-sm font-bold text-navy">{title}</span>
      </div>
      {open && (
        <div className="fixed inset-0 z-50 flex" role="dialog" aria-modal="true">
          <div className="h-full w-64 max-w-[80vw] shadow-card" onClick={(e) => { if ((e.target as HTMLElement).closest('a')) setOpen(false); }}>{children}</div>
          <button type="button" aria-label={closeLabel} onClick={() => setOpen(false)} className="flex-1 bg-navy/40" />
        </div>
      )}
    </div>
  );
}
