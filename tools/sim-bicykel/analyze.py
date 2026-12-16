#!/usr/bin/env python3
"""Spracovanie výsledkov simulácie bicyklov: tabuľky (docs/sim-bicykel/tabulky.md), results.json a grafy.
Vstup: /tmp/simb/perf_*.json (výkonnosť, skutočný engine), /tmp/simw/out_*.jsonl (opotrebovanie)."""
import json, glob, os, collections
import numpy as np
import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt

OUT = '/home/claude/cycling-manager/docs/sim-bicykel'
os.makedirs(OUT, exist_ok=True)
LG = ['rookie', 'amateur', 'continental', 'pro', 'elite']
LGN = dict(rookie='Rookie', amateur='Amateur', continental='Continental', pro='Pro', elite='Elite')
CAP = dict(rookie=2, amateur=4, continental=6, pro=8, elite=10)
COMP = ['frame', 'wheels', 'tires', 'brakes', 'drivetrain']
CN = dict(frame='Rám', wheels='Kolesá', tires='Plášte', brakes='Brzdy', drivetrain='Pohon')
PROF = ['flat', 'hilly', 'classics', 'mountain']
PN = dict(flat='Rovina', hilly='Kopce', classics='Klasika', mountain='Hory')
C = ['#0d9488', '#d97706', '#3a566f', '#dc2626', '#7c3aed', '#15803d']
md = []
R = {}

def P(*a):
    md.append(' '.join(str(x) for x in a))

def table(head, rows):
    P('| ' + ' | '.join(head) + ' |'); P('|' + '|'.join(['---'] * len(head)) + '|')
    for r in rows: P('| ' + ' | '.join(str(x) for x in r) + ' |')
    P()

f1 = lambda x: f'{x:.1f}'.replace('.', ',')
f2 = lambda x: f'{x:.2f}'.replace('.', ',')
f0 = lambda x: f'{x:.0f}'

# ───────────────────────── ČASŤ 1: VÝKONNOSŤ ─────────────────────────
perf = {}
for fn in glob.glob('/tmp/simb/perf_*.json'):
    d = json.load(open(fn)); perf[(d['which'], d['profile'], d['fieldType'])] = d
def cell(which, prof, ft, name):
    d = perf.get((which, prof, ft));
    return None if not d else next((s for s in d['stats'] if s['name'] == name), None)
profs = [p for p in PROF if ('grid', p, 'narrow') in perf]
P('# Tabuľky simulácie bicyklov (generované skriptom analyze.py)\n')
P('## A. Výkonnosť – skutočný pretekový engine\n')
P('Pole 40 jazdcov, polovica (náhodná) na bicykli úrovne `cap`, druhá na úrovni 1; rovnaké polia a seedy vo všetkých variantoch. Δt = zmena času oproti behu, kde majú všetci úroveň 1 (záporné = rýchlejší). „Rozdiel proti ostatným“ = Δt ostatných − Δt vybavených (rozdiel v čase medzi oboma polovicami sa zvyšuje aj tým, že vybavení ťahajú skupiny).\n')
A1 = {}
for p in profs:
    P(f'### A1. {PN[p]} – maximálny bonus úrovne 10 oproti úrovni 1 a ligové stropy (pole „narrow“ = OVR 69–75)\n')
    rows = []
    for B in (2, 3, 4.5, 6):
        for cap in (2, 4, 6, 8, 10):
            s = cell('grid', p, 'narrow', f'B{B}_cap{cap}' if B != int(B) else f'B{int(B)}_cap{cap}')
            if not s: s = cell('grid', p, 'narrow', f'B{B}_cap{cap}')
            if not s: continue
            rel = s['dtOthers'] - s['dtEquipped']
            A1[(p, B, cap)] = s
            rows.append([f'{B} %'.replace('.', ','), cap, f1(s['dtEquipped']), f2(s['dtEquippedPct']), f1(rel), f1(s['rankGain']), f'{100*s["winShareVar"]:.0f} % ({100*s["winShareBase"]:.0f} %)'])
    table(['Max. bonus L10', 'Úroveň bicykla', 'Δt vybavených (s)', 'Δt (%)', 'Rozdiel proti ostatným (s)', 'Zisk poradia (miest)', 'Víťaz z vybavených (pred bicyklom)'], rows)
R['A1'] = {f'{k[0]}|{k[1]}|{k[2]}': {'dt': v['dtEquipped'], 'pct': v['dtEquippedPct'], 'rel': v['dtOthers'] - v['dtEquipped'], 'rank': v['rankGain'], 'win': v['winShareVar'], 'win0': v['winShareBase'], 'se': v['dtEquippedSe']} for k, v in A1.items()}

# ekvivalent v OVR
P('### A2. Ekvivalent bicykla v bodoch OVR (rozdiel proti ostatným ÷ rozdiel času na 1 bod OVR v poli)\n')
rows = []
for p in profs:
    sl = abs(perf[('grid', p, 'narrow')]['slope'])
    slw = abs(perf[('wide', p, 'wide')]['slope']) if ('wide', p, 'wide') in perf else None
    for B in (2, 3, 4.5, 6):
        s = A1.get((p, B, 10))
        if s: rows.append([PN[p], f'{B} %'.replace('.', ','), f1(s['dtOthers'] - s['dtEquipped']), f0(sl), f1((s['dtOthers'] - s['dtEquipped']) / sl), f0(slw) if slw else '—'])
table(['Profil', 'Max. bonus', 'Rozdiel času L10 vs L1 (s)', 's na 1 OVR (úzke pole)', 'Ekvivalent (OVR)', 's na 1 OVR (široké pole 65–95)'], rows)

# komponenty
P('### A3. Podiel komponentov na účinku (len jeden komponent na úrovni 10, max. bonus 4,5 %, váhy V1)\n')
rows = []; R['A3'] = {}
for p in profs:
    if ('comp', p, 'narrow') not in perf: continue
    full = cell('grid', p, 'narrow', 'B4.5_cap10')
    fr = (full['dtOthers'] - full['dtEquipped']) if full else None
    vals = {}
    for c in COMP:
        s = cell('comp', p, 'narrow', f'comp_V1_{c}')
        vals[c] = s['dtOthers'] - s['dtEquipped']
    tot = sum(vals.values())
    R['A3'][p] = {c: vals[c] for c in COMP}
    rows.append([PN[p]] + [f'{f1(vals[c])} s ({100*vals[c]/tot:.0f} %)' for c in COMP] + [f1(fr) if fr else '—'])
table(['Profil'] + [CN[c] for c in COMP] + ['Celý bicykel L10 (s)'], rows)

P('### A4. Citlivosť na rozdelenie váh a krivku úrovní (rozdiel proti ostatným, s; max. bonus 4,5 %)\n')
rows = []
for p in profs:
    if ('comp', p, 'narrow') not in perf: continue
    row = [PN[p]]
    for v in ('V1', 'V2', 'V3'):
        tot = sum((cell('comp', p, 'narrow', f'comp_{v}_{c}')['dtOthers'] - cell('comp', p, 'narrow', f'comp_{v}_{c}')['dtEquipped']) for c in COMP)
        row.append(f1(tot))
    a = cell('comp', p, 'narrow', 'comp_V1_lin_L4'); b = cell('comp', p, 'narrow', 'comp_V1_sqrt_L4'); c10 = cell('comp', p, 'narrow', 'comp_V1_sqrt_full')
    row += [f1(a['dtOthers'] - a['dtEquipped']), f1(b['dtOthers'] - b['dtEquipped']), f1(c10['dtOthers'] - c10['dtEquipped'])]
    rows.append(row)
table(['Profil', 'Súčet komponentov V1', 'V2 rovnomerne', 'V3 rám+kolesá', 'L4 lineárne', 'L4 klesajúci výnos', 'L10 klesajúci výnos'], rows)

P('### A5. Širšie pole (OVR 65–95): pravdepodobnosť, že jazdec na L10 predbehne jazdca, ktorý je o `gap` bodov OVR lepší a je na L1\n')
rows = []; R['A5'] = {}
for p in profs:
    for B in (2, 4.5, 6):
        nm = f'B{B}_cap10' if B != int(B) else f'B{int(B)}_cap10'
        s = cell('wide', p, 'wide', nm)
        if not s: continue
        pr = {x['bin']: x for x in s['pairs']}
        R['A5'][f'{p}|{B}'] = {k: [v['p0'], v['p1'], v['n']] for k, v in pr.items()}
        rows.append([PN[p], f'{B} %'.replace('.', ',')] + [f'{100*pr[b]["p0"]:.0f} → {100*pr[b]["p1"]:.0f} %' for b in ('0..2', '2..4', '4..99')])
table(['Profil', 'Max. bonus', 'lepší o 0–2 OVR (pred → po)', 'o 2–4', 'o 4+'], rows)

# grafy A
if profs:
    fig, ax = plt.subplots(1, 2, figsize=(11, 4.2))
    for i, p in enumerate(profs):
        xs = [2, 3, 4.5, 6]; ys = [A1[(p, B, 10)]['dtOthers'] - A1[(p, B, 10)]['dtEquipped'] for B in xs if (p, B, 10) in A1]
        ax[0].plot(xs[:len(ys)], ys, marker='o', color=C[i], label=PN[p], lw=2)
    ax[0].set_xlabel('Max. bonus bicykla L10 vs L1 (%)'); ax[0].set_ylabel('Rozdiel času oproti ostatným (s)'); ax[0].set_title('Čas získaný kompletným bicyklom L10'); ax[0].legend(frameon=False); ax[0].grid(alpha=.25)
    for i, p in enumerate(profs):
        caps = [2, 4, 6, 8, 10]; ys = [A1[(p, 4.5, c)]['dtOthers'] - A1[(p, 4.5, c)]['dtEquipped'] for c in caps if (p, 4.5, c) in A1]
        ax[1].plot(caps[:len(ys)], ys, marker='o', color=C[i], label=PN[p], lw=2)
    ax[1].set_xlabel('Úroveň všetkých komponentov (ligový strop)'); ax[1].set_ylabel('Rozdiel času oproti ostatným (s)'); ax[1].set_title('Pri max. bonuse 4,5 % podľa ligového stropu'); ax[1].legend(frameon=False); ax[1].grid(alpha=.25)
    for a in ax: a.spines[['top', 'right']].set_visible(False)
    plt.tight_layout(); plt.savefig(f'{OUT}/graf1_vykon_bicykla.png', dpi=130); plt.close()
    fig, ax = plt.subplots(figsize=(7.5, 4))
    bottom = np.zeros(len(profs))
    for j, c in enumerate(COMP):
        v = np.array([R['A3'][p][c] if p in R['A3'] else 0 for p in profs]); tot = np.array([sum(R['A3'][p].values()) if p in R['A3'] else 1 for p in profs])
        ax.bar([PN[p] for p in profs], 100 * v / tot, bottom=bottom, color=C[j], label=CN[c], width=.6, edgecolor='white'); bottom += 100 * v / tot
    ax.set_ylabel('Podiel na účinku (%)'); ax.set_title('Podiel komponentov podľa profilu etapy (váhy V1)'); ax.legend(frameon=False, ncol=5, loc='upper center', bbox_to_anchor=(.5, -.1)); ax.spines[['top', 'right']].set_visible(False)
    plt.tight_layout(); plt.savefig(f'{OUT}/graf2_podiel_komponentov.png', dpi=130); plt.close()

# ───────────────────────── ČASŤ 2: OPOTREBOVANIE ─────────────────────────
rows_w = []
for fn in glob.glob('/tmp/simw/out_*.jsonl'):
    for line in open(fn):
        if line.strip(): rows_w.append(json.loads(line))
W = {x['cfg']['id']: x for x in rows_w}
STG = {}  # priemerný počet etáp na Tour podľa ligy (z dát Tour)
import subprocess
VIS = dict(rookie=3, amateur=4, continental=4, pro=4, elite=5)
TOURLEN = [5, 5, 5, 3, 3]
for lg in LG: STG[lg] = np.mean([min(VIS[lg], n) for n in TOURLEN])
def met(x):
    r, c = x['r'], x['cfg']; per = r['managerSeasons']
    return dict(
        serv=sum(r['services']) / per, serv_c=[v / per for v in r['services']], visits=r['serviceVisits'] / per,
        repl=sum(r['replacements']) / per, repl_c=[v / per for v in r['replacements']],
        fail=r['failures'] / per, lost=r['timeLostSec'] / per, dnf=100 * r['dnf'] / r['toursAttempted'],
        dnfw=100 * r['dnfWear'] / r['toursAttempted'], dnfl=100 * r['dnfLife'] / r['toursAttempted'],
        fin=100 * r['toursFinished'] / r['toursAttempted'],
        life_st=[(r['lifeStages'][i] / r['lifeStagesN'][i]) if r['lifeStagesN'][i] else None for i in range(5)],
        life_n=r['lifeStagesN'], endwear=[v / r['wearEndN'] for v in r['wearEndSum']], exp=(r['expSum'] / r['expN']) if r['expN'] else None,
        perseason=r['perSeason'])
def sel(**kw):
    out = []
    for x in rows_w:
        c = x['cfg']
        if all((c.get(k) == v) for k, v in kw.items()): out.append(x)
    return out
def one(**kw):
    s = sel(**kw); return met(s[0]) if s else None

if rows_w:
    P('\n## B. Opotrebovanie, servis a DNF (experimentálny model; N = 3 000 manažérov × 6 sezón na konfiguráciu, spoločné náhodné vstupy)\n')
    P('Etapy podľa ligy: Rookie 3, Amateur 4, Continental 4, Pro 4, Elite 5 (`LEAGUE_RACE_DAYS`); Tour z `data/tours.ts` (5 Tour; dve majú len 3 etapy), 3 Tour za sezónu.\n')
    if os.path.exists('/tmp/simw/calib.json'):
        cal = json.load(open('/tmp/simw/calib.json')); R['calib'] = cal
        P('### B0. Kalibrácia: technické opotrebovanie (%) jednej Tour bez servisu, úroveň 1, bez náhodného šumu\n')
        P('Cieľ z dohôd (priemer cez 5 Tour, Rookie, prvé 3 etapy): rám 30, kolesá 60, plášte 90, brzdy 90, pohon 60.\n')
        rows = []
        for lg in LG:
            for r in cal['byLeague'][lg]:
                rows.append([LGN[lg], r['tour'], r['stages'], r['km']] + [f0(x) for x in r['wear']])
        table(['Liga', 'Tour', 'Etáp', 'km', 'Rám', 'Kolesá', 'Plášte', 'Brzdy', 'Pohon'], rows)
    # B1 kalibrácia
    P('### B1. Politiky servisu (bicykel na úrovni ligového stropu, životnosť stredná, zníženie opotrebovania L10 = 0,65)\n')
    pols = [('none', None, 'Bez servisu'), ('pretour', None, 'Servis iba pred Tour'), ('stage', None, 'Servis medzi každými etapami')] + [('auto', t, f'Auto servis pri {t} % opotrebovania') for t in (30, 40, 50, 60, 70, 80, 90)]
    R['B1'] = {}
    for lg in LG:
        P(f'**{LGN[lg]}** (úroveň {CAP[lg]}, {STG[lg]:.1f} etapy/Tour v priemere)\n')
        rows = []
        for pol, th, nm in pols:
            kw = dict(group='G1', league=lg, levels='cap', policy=pol)
            if th: kw['theta'] = th
            m = one(**kw)
            if not m: continue
            R['B1'][f'{lg}|{pol}|{th}'] = {k: m[k] for k in ('serv', 'visits', 'repl', 'fail', 'lost', 'dnf', 'dnfw', 'dnfl', 'fin')}
            rows.append([nm, f1(m['serv']), f1(m['visits']), f2(m['repl']), f2(m['fail']), f0(m['lost']), f1(m['dnf']), f1(m['fin'])])
        table(['Politika', 'Servisov komponentov / sezónu', 'Návštev servisu / sezónu', 'Výmen / sezónu', 'Porúch / sezónu', 'Strata času z porúch (s/sezónu)', 'DNF (% Tour)', 'Dokončené Tour (%)'], rows)

    P('### B2. Zníženie opotrebovania pri vyšších úrovniach (násobok pri L10; L1 = 1) – servis iba pred Tour / auto 60 %\n')
    rows = []; R['B2'] = {}
    for lg in LG:
        for w in (1.0, 0.8, 0.65, 0.5):
            a = one(group='G2', league=lg, wearL10=w, policy='pretour'); b = one(group='G2', league=lg, wearL10=w, policy='auto', theta=60)
            if a and b:
                R['B2'][f'{lg}|{w}'] = dict(pre_dnf=a['dnf'], auto_serv=b['serv'], auto_dnf=b['dnf'])
                rows.append([LGN[lg], f2(w), f1(a['dnf']), f1(b['serv']), f1(b['dnf']), f2(b['fail'])])
    table(['Liga', 'Násobok pri L10', 'DNF pri servise pred Tour (%)', 'Servisov komponentov / sezónu (auto 60 %)', 'DNF auto 60 % (%)', 'Porúch / sezónu (auto 60 %)'], rows)

    P('### B3. Životnosť – počet etáp, Tour a sezón pred nutnou výmenou (všetky komponenty na rovnakej úrovni, auto servis 60 %, 24 sezón)\n')
    R['B3'] = {}
    for lg in ('rookie', 'elite'):
        for life in ('short', 'medium', 'long'):
            rows = []
            for l in (1, 2, 4, 6, 8, 10):
                m = one(group='G3b', league=lg, life=life, levels=[l] * 5)
                if not m: continue
                row = [l]
                for i in range(5):
                    st = m['life_st'][i]
                    row.append('> 24 sez.' if st is None else f'{st:.0f} et. / {st/STG[lg]:.1f} Tour / {st/STG[lg]/3:.1f} sez.')
                    R['B3'][f'{lg}|{life}|{l}|{COMP[i]}'] = st
                rows.append(row)
            P(f'**{LGN[lg]}, životnosť „{ {"short":"krátka","medium":"stredná","long":"dlhá"}[life] }“**\n')
            table(['Úroveň'] + [CN[c] for c in COMP], rows)

    P('### B3c. Kombinácie rôznych úrovní (Elite, stredná životnosť) – priemerná životnosť v etapách\n')
    rows = []
    for combo in ([1, 10, 10, 10, 10], [10, 1, 1, 1, 1], [10, 10, 1, 1, 1], [1, 1, 10, 10, 1], [5, 5, 5, 5, 5], [1, 1, 1, 1, 10], [10, 10, 10, 10, 1]):
        m = one(group='G3c', league='elite', life='medium', levels=combo)
        if m: rows.append([str(combo)] + ['> 24 sez.' if m['life_st'][i] is None else f0(m['life_st'][i]) for i in range(5)] + [f2(m['repl']), f1(m['dnf'])])
    table(['Úrovne [rám, kolesá, plášte, brzdy, pohon]'] + [CN[c] for c in COMP] + ['Výmen / sezónu', 'DNF (%)'], rows)

    P('### B4. Počet výmen za sezónu podľa životnosti (ligový strop, auto 60 %) – podklad pre ekonomiku\n')
    rows = []; R['B4'] = {}
    for lg in LG:
        for life in ('short', 'medium', 'long'):
            for lv in ('cap', 'one'):
                m = one(group='G3', league=lg, life=life, levels=lv)
                if m:
                    R['B4'][f'{lg}|{life}|{lv}'] = dict(repl=m['repl'], repl_c=m['repl_c'], serv=m['serv'], dnf=m['dnf'])
                    rows.append([LGN[lg], { 'short': 'krátka', 'medium': 'stredná', 'long': 'dlhá' }[life], 'strop' if lv == 'cap' else 'L1'] + [f2(v) for v in m['repl_c']] + [f2(m['repl']), f1(m['serv']), f1(m['dnf'])])
    table(['Liga', 'Životnosť', 'Úroveň'] + [f'Výmen {CN[c]}' for c in COMP] + ['Výmen spolu / sezónu', 'Servisov / sezónu', 'DNF (%)'], rows)

    P('### B5. Rám – servis približne raz za sezónu (auto servis, hranica opotrebovania rámu)\n')
    rows = []; R['B5'] = {}
    for lg in LG:
        for fm, nm in (('km', 'podľa km (kalibrácia Rookie)'), ('season', 'normalizované na sezónu (30 %/Tour × 3)')):
            row = [LGN[lg], nm]
            for th in (60, 70, 80):
                m = one(group='G5', league=lg, frameMode=fm, theta=th)
                row.append(f2(m['serv_c'][0]) if m else '—')
                if m: R['B5'][f'{lg}|{fm}|{th}'] = m['serv_c'][0]
            rows.append(row)
    table(['Liga', 'Režim opotrebovania rámu', 'Servisov rámu / sezónu (hranica 60 %)', '(70 %)', '(80 %)'], rows)

    P('### B6. Mechanik (Amateur a vyššie; auto servis 60 %, stredná životnosť; bonusy pri 100 % skúsenostiach)\n')
    rows = []; R['B6'] = {}
    names = dict(M0='bez mechanika', M1='M1: 10 / 10 / 20', M2='M2: 20 / 20 / 35', M3='M3: 30 / 30 / 50', T30='len technické 30', P30='len trvalé 30', F50='len poruchy 50')
    for lg in LG[1:]:
        base = one(group='G4', league=lg, preset='M0', expmode='real', policy='auto')
        for pr in ('M0', 'M1', 'M2', 'M3', 'T30', 'P30', 'F50'):
            for em in ('real', '100'):
                if pr == 'M0' and em == '100': continue
                m = one(group='G4', league=lg, preset=pr, expmode=em, policy='auto')
                if not m: continue
                R['B6'][f'{lg}|{pr}|{em}'] = {k: m[k] for k in ('serv', 'repl', 'fail', 'dnf', 'exp')}
                d = lambda k: '—' if (pr == 'M0') else f'{100*(m[k]/base[k]-1):+.0f} %'.replace('.', ',') if base[k] else '—'
                rows.append([LGN[lg], names[pr], 'reálny rast' if em == 'real' else '100 %', f0(m['exp']) + ' %' if m['exp'] else '—', f1(m['serv']), d('serv'), f2(m['repl']), d('repl'), f2(m['fail']), d('fail'), f1(m['dnf'])])
    table(['Liga', 'Bonusy T/P/F (%)', 'Skúsenosti', 'Priem. skúsenosti', 'Servisov/sez.', 'Δ', 'Výmen/sez.', 'Δ', 'Porúch/sez.', 'Δ', 'DNF (%)'], rows)

    P('### B6b. Účinok mechanika podľa skúseností (bonusy M3: 30 / 30 / 50 %)\n')
    rows = []
    for lg in LG[1:]:
        for e in ('0', '25', '50', '75', '100'):
            m = one(group='G4', league=lg, preset='M3', expmode=e, policy='auto') if e != '100' else one(group='G4', league=lg, preset='M3', expmode='100', policy='auto')
            if e == '0': m = one(group='G4', league=lg, preset='M3', expmode='0', policy='auto')
            if m: rows.append([LGN[lg], f'{e} %', f1(m['serv']), f2(m['repl']), f2(m['fail']), f1(m['dnf'])])
    table(['Liga', 'Skúsenosti mechanika', 'Servisov/sez.', 'Výmen/sez.', 'Porúch/sez.', 'DNF (%)'], rows)

    P('### B6c. Rast skúseností: mechanik od klubovej sezóny c0 (M3, auto 60 %) – podľa sezóny v lige\n')
    rows = []
    for lg in ('amateur', 'elite'):
        for em in ('real', 'real_c0=3', 'real_c0=5'):
            x = sel(group='G4', league=lg, preset='M3', expmode=em, policy='auto')
            if not x: continue
            ps = x[0]['r']['perSeason']; mm = met(x[0])
            rows.append([LGN[lg], em] + [f"{p['services']/(x[0]['cfg']['N']):.1f}".replace('.', ',') for p in ps] + [f0(mm['exp'])])
    table(['Liga', 'Hire', 'S1', 'S2', 'S3', 'S4', 'S5', 'S6', 'Priem. skúsenosti %'], rows)

    P('### B7. Citlivosť na základné riziko porúch (na komponent a etapu; 1 % je základ)\n')
    rows = []
    for lg in LG:
        for fb in (0.005, 0.01, 0.02):
            a = one(group='G6', league=lg, failBase=fb, policy='pretour'); b = one(group='G6', league=lg, failBase=fb, policy='auto')
            if a and b: rows.append([LGN[lg], f'{100*fb:.1f} %'.replace('.', ','), f2(a['fail']), f2(b['fail'])])
    table(['Liga', 'Základ', 'Porúch/sezónu (servis pred Tour)', 'Porúch/sezónu (auto 60 %)'], rows)

    P('### B8. Alternatívne ciele opotrebovania (násobok cieľov 90/90/60/60 % pre plášte, brzdy, pohon, kolesá; rám bez zmeny) – DNF (% Tour) / servisov za sezónu\n')
    rows = []; R['B8'] = {}
    for lg in LG:
        for ws in (1.0, 0.7, 0.5):
            row = [LGN[lg], f'×{ws}'.replace('.', ',') + (' (dohodnuté 90/90/60/60)' if ws == 1.0 else f' ({int(90*ws)}/{int(90*ws)}/{int(60*ws)}/{int(60*ws)})')]
            for pol, th in (('pretour', None), ('auto', 40), ('auto', 50), ('auto', 60), ('auto', 70)):
                if ws == 1.0: m = one(group='G1', league=lg, levels='cap', policy=pol, **({'theta': th} if th else {}))
                else: m = one(group='G8', league=lg, wearScale=ws, policy=pol, **({'theta': th} if th else {}))
                row.append(f"{m['dnf']:.1f} % / {m['serv']:.1f}" if m else '—')
                if m: R['B8'][f'{lg}|{ws}|{pol}|{th}'] = dict(dnf=m['dnf'], serv=m['serv'])
            rows.append(row)
    table(['Liga', 'Cieľ opotrebovania', 'Servis pred Tour', 'Auto 40 %', 'Auto 50 %', 'Auto 60 %', 'Auto 70 %'], rows)

    P('### B6d. Mechanik pri rozumnom nastavení auto servisu (hranica 40 %; bonusy pri 100 % skúsenostiach)\n')
    rows = []
    for lg in LG[1:]:
        base = one(group='G4b', league=lg, preset='M0', expmode='real')
        for pr in ('M0', 'M2', 'M3'):
            for em in ('real', '100'):
                if pr == 'M0' and em == '100': continue
                m = one(group='G4b', league=lg, preset=pr, expmode=em)
                if not m: continue
                d = lambda k: '—' if pr == 'M0' else (f"{100*(m[k]/base[k]-1):+.0f} %".replace('.', ',') if base[k] else '—')
                rows.append([LGN[lg], {'M0': 'bez mechanika', 'M2': 'M2: 20/20/35', 'M3': 'M3: 30/30/50'}[pr], 'reálny rast' if em == 'real' else '100 %', f1(m['serv']), d('serv'), f2(m['repl']), d('repl'), f2(m['fail']), d('fail'), f1(m['dnf'])])
    table(['Liga', 'Bonusy T/P/F (%)', 'Skúsenosti', 'Servisov/sez.', 'Δ', 'Výmen/sez.', 'Δ', 'Porúch/sez.', 'Δ', 'DNF (%)'], rows)

    P('### B9. Zostup: čo sa stane so životnosťou pri automatickom znížení úrovne (Pro L8 → Amateur L4) – dva možné výklady\n')
    LIFE = {'short': ([15, 9, 3, 3, 6], 2), 'medium': ([30, 18, 6, 6, 12], 3), 'long': ([60, 36, 12, 12, 24], 4)}
    cap = lambda life, ci, l: LIFE[life][0][ci] * (1 + (LIFE[life][1] - 1) * (l - 1) / 9)
    rows = []
    for life in ('short', 'medium', 'long'):
        for ci in (0, 2):
            for used in (0.25, 0.5, 0.75):
                c8, c4 = cap(life, ci, 8), cap(life, ci, 4); rem = (1 - used) * c8
                rows.append([{'short': 'krátka', 'medium': 'stredná', 'long': 'dlhá'}[life], CN[COMP[ci]], f'{int(used*100)} %', f'{rem:.1f}', f'{min(rem, c4):.1f} ({100*min(rem, c4)/c4:.0f} % novej kapacity)', f'{(1-used)*c4:.1f} ({100*(1-used):.0f} %)'])
    table(['Životnosť', 'Komponent', 'Spotrebované na L8', 'Zostáva (Tour)', 'A) zachová sa absolútna zostávajúca životnosť (max. kapacita L4)', 'B) zachová sa pomerná zostávajúca životnosť'], rows)

    # grafy B
    fig, ax = plt.subplots(1, 2, figsize=(11, 4.2))
    for i, lg in enumerate(LG):
        xs, ys, zs = [], [], []
        for th in (30, 40, 50, 60, 70, 80, 90):
            m = one(group='G1', league=lg, levels='cap', policy='auto', theta=th)
            if m: xs.append(th); ys.append(m['serv']); zs.append(m['dnf'])
        ax[0].plot(xs, ys, marker='o', color=C[i], label=LGN[lg], lw=2); ax[1].plot(xs, zs, marker='o', color=C[i], label=LGN[lg], lw=2)
    ax[0].set_ylabel('Servisov komponentov / sezónu'); ax[1].set_ylabel('DNF (% Tour)')
    for a in ax: a.set_xlabel('Hranica auto servisu (opotrebovanie %)'); a.grid(alpha=.25); a.spines[['top', 'right']].set_visible(False)
    ax[0].set_title('Počet servisov podľa hranice'); ax[1].set_title('Technické DNF podľa hranice'); ax[0].legend(frameon=False)
    plt.tight_layout(); plt.savefig(f'{OUT}/graf3_servis_hranica.png', dpi=130); plt.close()
    fig, ax = plt.subplots(figsize=(8, 4.2))
    labs = ['Bez servisu', 'Pred Tour', 'Medzi etapami', 'Auto 60 %']
    w = .16
    for i, lg in enumerate(LG):
        vals = []
        for pol, th in (('none', None), ('pretour', None), ('stage', None), ('auto', 60)):
            kw = dict(group='G1', league=lg, levels='cap', policy=pol);
            if th: kw['theta'] = th
            m = one(**kw); vals.append(m['dnf'] if m else 0)
        ax.bar(np.arange(4) + (i - 2) * w, vals, w, color=C[i], label=LGN[lg], edgecolor='white')
    ax.set_xticks(range(4)); ax.set_xticklabels(labs); ax.set_ylabel('DNF (% Tour)'); ax.set_title('Technické DNF podľa politiky servisu'); ax.legend(frameon=False, ncol=5); ax.spines[['top', 'right']].set_visible(False)
    plt.tight_layout(); plt.savefig(f'{OUT}/graf4_dnf_politiky.png', dpi=130); plt.close()
    fig, ax = plt.subplots(1, 3, figsize=(12, 3.8))
    for j, (k, t) in enumerate((('serv', 'Servisov / sezónu'), ('repl', 'Výmen / sezónu'), ('fail', 'Porúch / sezónu'))):
        for i, pr in enumerate(('M1', 'M2', 'M3')):
            ys = []
            for lg in LG[1:]:
                b = one(group='G4', league=lg, preset='M0', expmode='real', policy='auto'); m = one(group='G4', league=lg, preset=pr, expmode='real', policy='auto')
                ys.append(100 * (m[k] / b[k] - 1) if (m and b and b[k]) else 0)
            ax[j].bar(np.arange(4) + (i - 1) * .27, ys, .27, color=C[i], label=names[pr])
        ax[j].set_xticks(range(4)); ax[j].set_xticklabels([LGN[l] for l in LG[1:]], fontsize=8); ax[j].set_title(t + ' – zmena (%)'); ax[j].spines[['top', 'right']].set_visible(False); ax[j].axhline(0, color='k', lw=.6)
    ax[0].legend(frameon=False, fontsize=8)
    plt.tight_layout(); plt.savefig(f'{OUT}/graf5_mechanik.png', dpi=130); plt.close()

open(f'{OUT}/tabulky.md', 'w', encoding='utf-8').write('\n'.join(md))
json.dump(R, open(f'{OUT}/results.json', 'w'), indent=1)
print('OK', len(md), 'riadkov;', 'perf buniek', len(perf), 'wear konfigurácií', len(rows_w))
