#!/usr/bin/env python3
"""Spracovanie výstupov sim.ts -> docs/sim-trener/results.json, tabulky.md a grafy. Cita /tmp/simres (binarne vystupy po jazdcoch)."""
import numpy as np, json, os, sys
R = '/tmp/simres/'; OUT = '/home/claude/cycling-manager/docs/sim-trener/'; NAGE = 22; AG = np.arange(17, 39)
BM = [0, 10, 20, 25, 30, 40, 50]; SC = ['long', 'repl', 'ideal']; TH = [80, 100, 120, 140, 160, 180]
SCN = {'none': 'Bez trénera', 'long': 'Dlhodobo zamestnaný tréner', 'repl': 'Pravidelná výmena za lepšieho', 'ideal': 'Tréner stále 100 % (horná hranica)'}
def nm(t, sc, b, l): return f'{t}_{sc}_b{b}_l{l}' if b else f'{t}_none_b0_l{l}'
_c = {}
def ld(name, kind='ovrP'):
    k = (name, kind)
    if k not in _c:
        a = np.fromfile(R + f'{name}.{kind}.bin', dtype=np.int16).reshape(-1, NAGE).astype(np.float32); a[a < 0] = np.nan; _c[k] = a
    return _c[k]
def pop(t): return json.load(open(R + f'pop_{t}.json'))
def cmax(a): return np.nanmax(a, axis=1)
def peak_age(a): return 17 + np.nanargmax(np.where(np.isnan(a), -1, a), axis=1)
def st(v):
    v = v[~np.isnan(v)]
    return dict(mean=float(v.mean()), median=float(np.median(v)), p10=float(np.percentile(v, 10)), p50=float(np.percentile(v, 50)), p90=float(np.percentile(v, 90)),
                p95=float(np.percentile(v, 95)), p99=float(np.percentile(v, 99)), max=float(v.max()), n=int(len(v)))
def share(v, t): v = v[~np.isnan(v)]; return float(100 * (v >= t).mean())
f1 = lambda x: f'{x:.1f}'
def md(head, rows): return '| ' + ' | '.join(head) + ' |\n|' + '---|' * len(head) + '\n' + '\n'.join('| ' + ' | '.join(map(str, r)) + ' |' for r in rows) + '\n'
res = {}; out = []
def sec(t): out.append('\n' + t + '\n')

# ---------- hlavny jazdec ----------
P = pop('main'); pot = np.array(P['pot']); tra = np.array(P['tra']); shp = np.array(P['shape']); sa = np.array(P['startAge'])
N = len(pot)
for mode, kind in [('PROD (implementované: Skúsenosti a Taktika sa nemenia)', 'ovrP'), ('EXP (s odhadovaným rastom Skúseností a Taktiky z pretekov, F4 kandidát B)', 'ovrE')]:
    for tc in [3]:
        base = cmax(ld(nm('main', 'none', 0, tc), kind))
        for sc in SC:
            rows = []
            for b in BM:
                a = ld(nm('main', sc, b, tc), kind); c = cmax(a); s = st(c)
                rows.append([f'{b} %', f1(s['mean']), f1(s['median']), f1(s['p10']), f1(s['p90']), f1(s['p95']), f1(s['p99']), int(s['max']), f'{(c - base).mean():+.2f}', f'{100 * (c - base).mean() / base.mean():+.1f} %'])
            sec(f'#### Hlavný jazdec, tréningové centrum stupeň 3, {SCN[sc]}, režim {mode}: maximálne OVR kariéry ({N} jazdcov)')
            out.append(md(['Max. bonus', 'Priemer', 'Medián', 'P10', 'P90', 'P95', 'P99', 'Max', 'Δ priemer vs bez trénera', 'Δ %'], rows))
            res[f'main_{kind}_{sc}_careerMax'] = {str(b): st(cmax(ld(nm('main', sc, b, tc), kind))) for b in BM}

# ---------- vek: priemerne OVR po sezonach a kategoriach ----------
def by_age(a): return [float(np.nanmean(a[:, i])) for i in range(NAGE)]
CATS = [('17–19', 17, 19), ('20–23', 20, 23), ('24–27', 24, 27), ('28–31', 28, 31), ('32–35', 32, 35), ('36–38', 36, 38)]
def cat_mean(a, lo, hi): return float(np.nanmean(a[:, lo - 17:hi - 17 + 1]))
for kind, lab in [('ovrP', 'PROD'), ('ovrE', 'EXP')]:
    for sc in ['ideal', 'long']:
        rows = []
        for b in BM:
            a = ld(nm('main', sc, b, 3), kind); ba = by_age(a)
            rows.append([f'{b} %'] + [f1(ba[x - 17]) for x in (17, 19, 21, 23, 25, 27, 29, 31, 33, 35, 38)])
        sec(f'#### Priemerné OVR podľa veku ({lab}, {SCN[sc]}, TC 3)')
        out.append(md(['Max. bonus'] + [f'{x}' for x in (17, 19, 21, 23, 25, 27, 29, 31, 33, 35, 38)], rows))
        rows = []
        for b in BM:
            a = ld(nm('main', sc, b, 3), kind); rows.append([f'{b} %'] + [f1(cat_mean(a, lo, hi)) for _, lo, hi in CATS])
        sec(f'#### Priemerné OVR podľa vekových kategórií ({lab}, {SCN[sc]}, TC 3)')
        out.append(md(['Max. bonus'] + [c[0] for c in CATS], rows))
    res[f'main_{kind}_byAge_ideal'] = {str(b): by_age(ld(nm('main', 'ideal', b, 3), kind)) for b in BM}
    res[f'main_{kind}_byAge_long'] = {str(b): by_age(ld(nm('main', 'long', b, 3), kind)) for b in BM}

# ---------- vrchol, prahy ----------
for kind, lab in [('ovrP', 'PROD'), ('ovrE', 'EXP')]:
    for sc in ['long', 'ideal']:
        rows = []
        for b in BM:
            a = ld(nm('main', sc, b, 3), kind); c = cmax(a); pa = peak_age(a)
            rows.append([f'{b} %', f1(pa.mean()), int(np.median(pa))] + [f'{share(c, t):.2f}' for t in TH])
        sec(f'#### Vek výkonnostného vrcholu a podiel jazdcov, ktorí kedykoľvek v kariére dosiahli OVR ≥ prah ({lab}, {SCN[sc]}, TC 3)')
        out.append(md(['Max. bonus', 'Vek vrcholu Ø', 'medián'] + [f'≥{t} (%)' for t in TH], rows))
        res[f'main_{kind}_{sc}_thresholds'] = {str(b): {str(t): share(cmax(ld(nm('main', sc, b, 3), kind)), t) for t in TH} for b in BM}
        res[f'main_{kind}_{sc}_peakAge'] = {str(b): float(peak_age(ld(nm('main', sc, b, 3), kind)).mean()) for b in BM}

# ---------- atributy ----------
ATTR = ['climbing', 'hills', 'flat', 'sprint', 'timeTrial', 'endurance', 'acceleration', 'descending', 'bikeHandling', 'cornering', 'packRiding', 'wetHandling', 'roughSurface', 'positioning', 'attackTiming', 'reaction', 'energyManagement', 'breakawaySkill', 'experience']
def means(name):
    j = json.load(open(R + name + '.json')); s = np.array(j['sums']).reshape(NAGE, -1); c = np.array(j['cnt']); return s / np.maximum(c, 1)[:, None], c
sec('#### Vývoj atribútov podľa veku (priemer všetkých jazdcov; hlavný jazdec TC 3, tréner stále 100 % pri max. bonuse 0 / 30 / 50 %)')
from importlib import import_module
sk = ['climbing', 'hills', 'flat', 'sprint', 'timeTrial', 'endurance', 'acceleration', 'descending', 'bikeHandling', 'cornering', 'packRiding', 'wetHandling', 'roughSurface']
# poradie atributov v sums = SKILL_ATTRIBUTES z hry; nacitame z JSON-u, ktory ho ulozi sim.ts neskor; fallback nizsie
order = json.load(open(R + 'attr_order.json')) if os.path.exists(R + 'attr_order.json') else None
if order:
    ix = {k: i for i, k in enumerate(order)}
    for ages in [(20, 25, 30, 35)]:
        rows = []
        for b in (0, 30, 50):
            m, c = means(nm('main', 'ideal', b, 3))
            for k in sk + ['experience']:
                pass
        for k in sk:
            r = [k]
            for b in (0, 30, 50):
                m, _ = means(nm('main', 'ideal', b, 3)); r += [f1(m[a - 17, ix[k]]) for a in ages]
            rows.append(r)
        head = ['Atribút'] + [f'{b}% @{a}' for b in (0, 30, 50) for a in ages]
        out.append(md(head, rows))
# najvyssi fyzicky atribut (maxP): podiel jazdcov, co ho dotiahli blizko maxima
rows = []
for b in (0, 20, 30, 50):
    a = ld(nm('main', 'ideal', b, 3), 'maxP'); r = [f'{b} %']
    for age in (23, 26, 30):
        v = a[:, age - 17]; r += [f'{share(v, 190):.1f}', f'{share(v, 200):.1f}']
    first = []
    for t in (150, 180):
        hit = np.where(np.isnan(a), -1, a) >= t; anyh = hit.any(axis=1); fa = 17 + hit.argmax(axis=1); first.append(f'{np.median(fa[anyh]):.0f} ({100 * anyh.mean():.0f} %)' if anyh.any() else '–')
    rows.append(r + first)
sec('#### Najvyšší fyzický atribút: podiel jazdcov so ≥190 a =200 vo veku 23/26/30 a medián veku, keď ho prvýkrát dosiahli ≥150 / ≥180 (v zátvorke podiel jazdcov, ktorí to dosiahli); tréner stále 100 %')
out.append(md(['Max. bonus', '≥190 @23', '=200 @23', '≥190 @26', '=200 @26', '≥190 @30', '=200 @30', 'vek 1. ≥150', 'vek 1. ≥180'], rows))
res['maxP_ideal'] = {str(b): {str(age): [share(ld(nm('main', 'ideal', b, 3), 'maxP')[:, age - 17], 190), share(ld(nm('main', 'ideal', b, 3), 'maxP')[:, age - 17], 200)] for age in (23, 26, 30)} for b in BM}

# ---------- segmenty ----------
SEG = [('Slabý talent (Pot < 40)', pot < 40), ('Nižší priemer (40–59)', (pot >= 40) & (pot < 60)), ('Vyšší priemer (60–74)', (pot >= 60) & (pot < 75)), ('Dobrý (75–87)', (pot >= 75) & (pot < 88)), ('Výnimočný (Pot ≥ 88)', pot >= 88)]
TSEG = [('Trénovateľnosť < 35', tra < 35), ('35–65', (tra >= 35) & (tra <= 65)), ('> 65', tra > 65)]
for kind, lab in [('ovrP', 'PROD'), ('ovrE', 'EXP')]:
    base = cmax(ld(nm('main', 'none', 0, 3), kind))
    for grp, gname in [(SEG, 'potenciál'), (TSEG, 'trénovateľnosť')]:
        rows = []
        for name, m in grp:
            r = [name, int(m.sum()), f1(base[m].mean())]
            for b in (10, 20, 30, 40, 50):
                c = cmax(ld(nm('main', 'ideal', b, 3), kind)); r.append(f'{(c[m] - base[m]).mean():+.2f}')
            rows.append(r)
        sec(f'#### Prírastok maximálneho OVR kariéry vs bez trénera podľa {gname} ({lab}, tréner stále 100 %, TC 3); stĺpec „bez“ = priemerné max. OVR bez trénera')
        out.append(md(['Skupina', 'N', 'bez'] + [f'+{b} %' for b in (10, 20, 30, 40, 50)], rows))
        res[f'seg_{gname}_{kind}'] = {name: {str(b): float((cmax(ld(nm('main', 'ideal', b, 3), kind))[m] - base[m]).mean()) for b in (10, 20, 30, 40, 50)} for name, m in grp}
SH = ['Vrchár', 'Šprintér', 'Časovkár', 'Puncheur', 'Klasikár', 'Únikár', 'Univerzál']
base = cmax(ld(nm('main', 'none', 0, 3), 'ovrP')); rows = []
for i, n_ in enumerate(SH):
    m = shp == i; r = [n_, int(m.sum()), f1(base[m].mean())]
    for b in (20, 30, 50): c = cmax(ld(nm('main', 'ideal', b, 3), 'ovrP')); r.append(f'{(c[m] - base[m]).mean():+.2f}')
    rows.append(r)
sec('#### Prírastok maximálneho OVR podľa typu jazdca (PROD, tréner stále 100 %, TC 3)')
out.append(md(['Typ', 'N', 'bez', '+20 %', '+30 %', '+50 %'], rows))

# ---------- tréningové centrum ----------
for kind, lab in [('ovrP', 'PROD'), ('ovrE', 'EXP')]:
    rows = []
    for tc in (1, 3, 5):
        r = [f'stupeň {tc}']
        for b, sc in [(0, 'none'), (20, 'ideal'), (30, 'ideal'), (50, 'ideal'), (30, 'long'), (30, 'repl')]:
            r.append(f1(cmax(ld(nm('main', sc, b, tc), kind)).mean()))
        rows.append(r)
    sec(f'#### Priemerné maximálne OVR kariéry podľa stupňa tréningového centra ({lab})')
    out.append(md(['TC', 'bez trénera', '20 % stále', '30 % stále', '50 % stále', '30 % dlhodobý', '30 % výmeny'], rows))
    res[f'tc_{kind}'] = {tc: {f'{sc}{b}': float(cmax(ld(nm('main', sc, b, tc), kind)).mean()) for b, sc in [(0, 'none'), (20, 'ideal'), (30, 'ideal'), (50, 'ideal'), (30, 'long'), (30, 'repl')]} for tc in (1, 3, 5)}

# ---------- elite kombinacia ----------
E = pop('elite'); ep = np.array(E['pot']); et = np.array(E['tra'])
for kind, lab in [('ovrP', 'PROD'), ('ovrE', 'EXP')]:
    rows = []
    cfgs = [('Bez trénera, TC 1', nm('elite', 'none', 0, 1) if False else 'elite_none_b0_l1')] + [('Bez trénera, TC 5', 'elite_none_b0_l5')]
    for b in (10, 20, 25, 30, 40, 50):
        for sc in ('long', 'ideal'):
            cfgs.append((f'{b} % {SCN[sc].split(" (")[0].lower()}, TC 5', f'elite_{sc}_b{b}_l5'))
    for label, name in cfgs:
        if not os.path.exists(R + name + '.json'): continue
        a = ld(name, kind); c = cmax(a); s = st(c); pa = peak_age(a)
        rows.append([label, f1(s['mean']), f1(s['median']), f1(s['p90']), f1(s['p99']), int(s['max']), f1(pa.mean())] + [f'{share(c, t):.1f}' for t in (140, 160, 170, 180, 190)])
    sec(f'#### Výnimočné talenty (Potenciál ≥ 88, N = {len(ep)}): kombinácia trénera a tréningového centra 5 ({lab}); maximálne OVR kariéry a podiely')
    out.append(md(['Scenár', 'Priemer', 'Medián', 'P90', 'P99', 'Max', 'Vek vrcholu', '≥140', '≥160', '≥170', '≥180', '≥190'], rows))
hi = (et >= 80)
rows = []
for kind in ('ovrP', 'ovrE'):
    for label, name in [('TC 1, bez trénera', 'elite_none_b0_l1'), ('TC 5, bez trénera', 'elite_none_b0_l5'), ('TC 5, tréner 100 %, max. bonus 30 %', 'elite_ideal_b30_l5'), ('TC 5, tréner 100 %, max. bonus 50 %', 'elite_ideal_b50_l5')]:
        c = cmax(ld(name, kind)); rows.append([kind[-1].replace('P', 'PROD').replace('E', 'EXP'), label, int(hi.sum()), f1(c[hi].mean()), f1(np.median(c[hi])), f'{share(c[hi], 160):.1f}', f'{share(c[hi], 180):.1f}'])
sec('#### Výnimočný talent a vysoká trénovateľnosť (Pot ≥ 88 a Trénovateľnosť ≥ 80)')
out.append(md(['Režim', 'Scenár', 'N', 'Priemer max. OVR', 'Medián', '≥160 (%)', '≥180 (%)'], rows))
for lab, nme in [('ukazovateľ rýchlosti: maximálny fyzický atribút ≥ 190 vo veku 23 / 26 (výnimočné talenty, TC 5)', None)]:
    rows = []
    for label, name in [('Bez trénera, TC 1', 'elite_none_b0_l1'), ('Bez trénera, TC 5', 'elite_none_b0_l5')] + [(f'Tréner 100 %, +{b} %, TC 5', f'elite_ideal_b{b}_l5') for b in (20, 30, 50)]:
        a = ld(name, 'maxP'); rows.append([label, f'{share(a[:, 6], 190):.1f}', f'{share(a[:, 9], 190):.1f}', f'{share(a[:, 13], 190):.1f}', f'{share(a[:, 13], 200):.1f}'])
    sec('#### ' + lab + ' – vek 23, 26, 30 (≥190) a 30 (=200)')
    out.append(md(['Scenár', '≥190 @23', '≥190 @26', '≥190 @30', '=200 @30'], rows))
res['elite'] = {n_: {'ovrP': st(cmax(ld(n_, 'ovrP'))), 'ovrE': st(cmax(ld(n_, 'ovrE')))} for n_ in ['elite_none_b0_l1', 'elite_none_b0_l5'] + [f'elite_{sc}_b{b}_l5' for b in (10, 20, 25, 30, 40, 50) for sc in SC]}

# ---------- akademia ----------
for t in ('u19', 'u23'):
    Pp = pop(t); sa_ = np.array(Pp['startAge']); n_ = len(sa_); maxa = 19 if t == 'u19' else 23
    for lvl in (1, 15):
        base_exit = np.fromfile(R + f'{nm(t, "none", 0, lvl)}.exit.bin', dtype=np.int16).astype(float)
        rows = []
        for b in BM:
            for sc in (['none'] if b == 0 else SC):
                name = nm(t, sc, b, lvl); ex = np.fromfile(R + name + '.exit.bin', dtype=np.int16).astype(float); s = st(ex)
                a = ld(name, 'ovrP'); c = cmax(a)
                aE = ld(name, 'ovrE'); cE = cmax(aE)
                rows.append([f'{b} %', SCN[sc].split(' (')[0], f1(s['mean']), f1(s['median']), f1(s['p10']), f1(s['p90']), f1(s['p95']), f1(s['p99']), int(s['max']), f'{(ex - base_exit).mean():+.2f}',
                             f1(c.mean()), f1(cE.mean()), f1(np.median(cE))])
        sec(f'#### Akadémia {t.upper()} ({n_} juniorov), úroveň akadémie {lvl} (bonus {0 if lvl == 1 else 20} %): OVR pri odchode a následná kariéra (TC 3 po odchode)')
        out.append(md(['Max. bonus', 'Tréner', 'Ø OVR pri odchode', 'Medián', 'P10', 'P90', 'P95', 'P99', 'Max', 'Δ vs bez trénera', 'Ø max. OVR PROD', 'Ø max. OVR EXP', 'Medián max. EXP'], rows))
        res[f'ac_{t}_l{lvl}'] = {f'{sc}{b}': {'exit': st(np.fromfile(R + nm(t, sc, b, lvl) + '.exit.bin', dtype=np.int16).astype(float)), 'careerP': st(cmax(ld(nm(t, sc, b, lvl), 'ovrP'))), 'careerE': st(cmax(ld(nm(t, sc, b, lvl), 'ovrE')))} for b in BM for sc in (['none'] if b == 0 else SC)}
    # OVR 5 rokov po odchode
    rows = []
    for lvl in (1, 15):
        for b, sc in [(0, 'none'), (30, 'ideal'), (50, 'ideal'), (30, 'long')]:
            a = ld(nm(t, sc, b, lvl), 'ovrE'); v = np.array([a[i, maxa + 5 - 17] for i in range(n_)])
            rows.append([lvl, f'{b} % {SCN[sc].split(" (")[0].lower()}'] + [f1(np.nanmean(np.array([a[i, maxa + d - 17] for i in range(n_)]))) for d in (0, 1, 3, 5, 8, 12)])
    sec(f'#### {t.upper()}: priemerné OVR (EXP) v jednotlivých rokoch po odchode (+0 = pri odchode)')
    out.append(md(['Akad. úroveň', 'Scenár', '+0', '+1', '+3', '+5', '+8', '+12'], rows))
# akademia vs hlavny jazdec: pomer rychlosti
sec('#### Porovnanie: OVR (PROD) vo veku 19 / 23 / 27 / 31 – hlavný jazdec (štart OVR 69–75, vek 17–20), U19 a U23 junior (bez trénera / tréner stále 100 %, max. bonus 30 %)')
rows = []
for lab, n_ in [('Hlavný jazdec TC 3, bez trénera', 'main_none_b0_l3'), ('Hlavný jazdec TC 3, 30 % stále', 'main_ideal_b30_l3'), ('U19 akadémia 1, bez trénera', 'u19_none_b0_l1'), ('U19 akadémia 15, 30 % stále', 'u19_ideal_b30_l15'), ('U23 akadémia 1, bez trénera', 'u23_none_b0_l1'), ('U23 akadémia 15, 30 % stále', 'u23_ideal_b30_l15')]:
    a = ld(n_, 'ovrP'); rows.append([lab] + [f1(np.nanmean(a[:, x - 17])) if not np.all(np.isnan(a[:, x - 17])) else '–' for x in (19, 23, 27, 31)])
out.append(md(['Skupina', '19', '23', '27', '31'], rows))

# ---------- rychlost rastu: vek prveho dosiahnutia prahov (medianovy jazdec, len tí, ktori prah dosiahli) ----------
for kind, lab, ths in [('ovrP', 'PROD', (90, 100, 110, 120)), ('ovrE', 'EXP', (120, 140, 160, 180))]:
    rows = []
    for b in BM:
        a = ld(nm('main', 'ideal', b, 3), kind); r = [f'{b} %']
        for t in ths:
            hit = np.where(np.isnan(a), -1, a) >= t; anyh = hit.any(axis=1); fa = 17 + hit.argmax(axis=1)
            r.append(f'{np.median(fa[anyh]):.0f} ({100 * anyh.mean():.0f} %)' if anyh.any() else '–')
        rows.append(r)
    sec(f'#### Medián veku, v ktorom jazdec PRVÝKRÁT dosiahne OVR ≥ prah ({lab}; v zátvorke podiel jazdcov, ktorí prah vôbec dosiahli); tréner stále 100 %, TC 3')
    out.append(md(['Max. bonus'] + [f'≥{t}' for t in ths], rows))
# ---------- trener: skusenosti ----------
tj = json.load(open(R + 'trainer.json'))
rows = []
for c in range(10):
    rows.append([c + 1, f1(tj['long'][c][1]), f1(tj['long'][c][2]), f"{tj['long'][c][3]:.0f} %", f1(tj['repl'][c][1]), f1(tj['repl'][c][2]), f"{tj['repl'][c][3]:.0f} %"])
sec('#### Skutočný vývoj skúseností trénera (10 000 manažérov; najlepšia z 3 ponúk pri najatí; maximum trhu 20/40/60/80/100 % podľa klubovej sezóny)')
out.append(md(['Klubová sezóna', 'Dlhodobý: Ø skúsenosti 1. týždeň', '10. týždeň', 'na 100 % (koniec sezóny)', 'Výmeny: 1. týždeň', '10. týždeň', 'na 100 %'], rows))
res['trainer'] = tj
# ---------- GRAFY ----------
import matplotlib; matplotlib.use('Agg'); import matplotlib.pyplot as plt
plt.rcParams.update({'font.size': 10, 'axes.grid': True, 'grid.alpha': .25, 'axes.spines.top': False, 'axes.spines.right': False})
COL = {0: '#444444', 10: '#7fb2d9', 20: '#2f80c0', 25: '#58a55c', 30: '#e0a020', 40: '#e07020', 50: '#c02020'}
fig, ax = plt.subplots(1, 2, figsize=(12, 4.2))
for j, (kind, lab) in enumerate([('ovrP', 'PROD (Skúsenosti a Taktika fixné)'), ('ovrE', 'EXP (s rastom Skúseností a Taktiky z pretekov)')]):
    for b in BM: ax[j].plot(AG, by_age(ld(nm('main', 'ideal', b, 3), kind)), color=COL[b], label=f'{b} %' if b else 'bez trénera', lw=2 if b in (0, 50) else 1.3)
    ax[j].set_title(lab); ax[j].set_xlabel('vek'); ax[j].set_ylabel('priemerné OVR')
ax[0].legend(title='max. bonus (tréner 100 %)', fontsize=8); plt.tight_layout(); plt.savefig(OUT + 'graf1_ovr_podla_veku.png', dpi=130); plt.close()
fig, ax = plt.subplots(1, 3, figsize=(14, 4))
for sc, st_ in [('long', '-'), ('repl', '--'), ('ideal', ':')]:
    ax[0].plot(BM, [cmax(ld(nm('main', sc, b, 3), 'ovrE')).mean() - cmax(ld(nm('main', 'none', 0, 3), 'ovrE')).mean() for b in BM], st_, marker='o', label=SCN[sc].split(' (')[0])
ax[0].set_title('Priemerný prírastok max. OVR (EXP)'); ax[0].set_xlabel('max. bonus trénera [%]'); ax[0].set_ylabel('OVR'); ax[0].legend(fontsize=8)
for t_, c_ in [(160, '#2f80c0'), (180, '#c02020')]:
    ax[1].plot(BM, [share(cmax(ld(nm('main', 'long', b, 3), 'ovrE')), t_) for b in BM], marker='o', color=c_, label=f'OVR ≥ {t_}')
ax[1].set_title('Všetci jazdci: podiel kariér s OVR ≥ prah (EXP)'); ax[1].set_xlabel('max. bonus [%]'); ax[1].set_ylabel('% jazdcov'); ax[1].legend()
for nme, c_ in [('elite_none_b0_l5', None)]:
    ax[2].plot(BM, [share(cmax(ld('elite_none_b0_l5' if b == 0 else f'elite_long_b{b}_l5', 'ovrE')), 180) for b in BM], marker='o', color='#c02020', label='OVR ≥ 180')
    ax[2].plot(BM, [share(ld('elite_none_b0_l5' if b == 0 else f'elite_long_b{b}_l5', 'maxP')[:, 6], 190) for b in BM], marker='s', color='#e07020', label='atribút ≥ 190 už vo veku 23')
ax[2].set_title('Výnimočné talenty (Pot ≥ 88), TC 5', fontsize=10); ax[2].set_xlabel('max. bonus [%]'); ax[2].set_ylabel('% jazdcov'); ax[2].legend(fontsize=8)
plt.tight_layout(); plt.savefig(OUT + 'graf2_dopad_bonusu.png', dpi=130); plt.close()
fig, ax = plt.subplots(1, 2, figsize=(12, 4))
for t_, a_ in [('u19', ax[0]), ('u23', ax[1])]:
    for lvl, st_ in [(1, '-'), (15, '--')]:
        a_.plot(BM, [np.fromfile(R + nm(t_, 'none' if b == 0 else 'long', b, lvl) + '.exit.bin', dtype=np.int16).astype(float).mean() for b in BM], st_, marker='o', label=f'akadémia úroveň {lvl}, dlhodobý tréner')
    a_.set_title(f'{t_.upper()}: priemerné OVR pri odchode'); a_.set_xlabel('max. bonus trénera [%]'); a_.set_ylabel('OVR'); a_.legend(fontsize=8)
plt.tight_layout(); plt.savefig(OUT + 'graf3_akademia_odchod.png', dpi=130); plt.close()
fig, ax = plt.subplots(1, 2, figsize=(12, 4))
for (name, m), c_ in zip(SEG, ['#7fb2d9', '#2f80c0', '#58a55c', '#e0a020', '#c02020']):
    ax[0].plot((10, 20, 30, 40, 50), [(cmax(ld(nm('main', 'ideal', b, 3), 'ovrE'))[m] - cmax(ld(nm('main', 'none', 0, 3), 'ovrE'))[m]).mean() for b in (10, 20, 30, 40, 50)], marker='o', color=c_, label=name)
ax[0].set_title('Prírastok max. OVR podľa potenciálu (EXP)'); ax[0].set_xlabel('max. bonus [%]'); ax[0].set_ylabel('OVR'); ax[0].legend(fontsize=7)
e = [('Bez trénera TC1', 'elite_none_b0_l1'), ('Bez trénera TC5', 'elite_none_b0_l5')] + [(f'{b} % TC5', f'elite_long_b{b}_l5') for b in (10, 20, 30, 50)]
ax[1].bar(range(len(e)), [share(cmax(ld(n_, 'ovrE')), 180) for _, n_ in e], color='#c02020'); ax[1].set_xticks(range(len(e))); ax[1].set_xticklabels([x for x, _ in e], rotation=30, ha='right', fontsize=8)
ax[1].set_title('Výnimočné talenty: podiel OVR ≥ 180 (EXP)'); ax[1].set_ylabel('% jazdcov')
plt.tight_layout(); plt.savefig(OUT + 'graf4_talenty.png', dpi=130); plt.close()

open(OUT + 'tabulky.md', 'w').write('\n'.join(out)); json.dump(res, open(OUT + 'results.json', 'w'))
print('tables', len(out))
