#!/usr/bin/env python3
"""v0.2.9 – cielené testy: tabuľky -> docs/sim-bicykel/tabulky_v029.md; vstup /tmp/simw3/out_*.jsonl"""
import json, glob
LG = ['rookie', 'amateur', 'continental', 'pro', 'elite']
LGN = dict(rookie='Rookie', amateur='Amateur', continental='Continental', pro='Pro', elite='Elite')
COMP = ['frame', 'wheels', 'tires', 'brakes', 'drivetrain']
CN = dict(frame='Rám', wheels='Kolesá', tires='Plášte', brakes='Brzdy', drivetrain='Pohon')
rows = []
for fn in sorted(glob.glob('/tmp/simw3/out_*.jsonl')):
    for l in open(fn):
        d = json.loads(l); r = d['r']; c = d['cfg']; ms = r['managerSeasons']; nt = max(1, r['toursAttempted'])
        rows.append(dict(c=c, dnf=100 * r['dnf'] / nt, dnfW=100 * r['dnfTourWear'] / nt, dnfL=100 * r['dnfTourLife'] / nt, wB=[100 * v / nt for v in r['dnfWearBy']], lB=[100 * v / nt for v in r['dnfLifeBy']],
            serv=sum(r['services']) / ms, servC=[x / ms for x in r['services']], visits=r['serviceVisits'] / ms, repl=sum(r['replacements']) / ms, replC=[x / ms for x in r['replacements']], mid=r['replMid'] / ms, fail=r['failures'] / ms,
            life=[r['lifeToursSum'][i] / r['lifeStagesN'][i] if r['lifeStagesN'][i] else 0 for i in range(5)]))
def sel(**k):
    o = [x for x in rows if all(x['c'].get(a) == b for a, b in k.items())]; return o[0] if o else None
f1 = lambda x: f'{x:.1f}'.replace('.', ','); f2 = lambda x: f'{x:.2f}'.replace('.', ','); pc = lambda x: f'{x:.1f} %'.replace('.', ',')
md = []; P = lambda *a: md.append(' '.join(str(x) for x in a))
def table(h, rs):
    P('| ' + ' | '.join(h) + ' |'); P('|' + '|'.join(['---'] * len(h)) + '|')
    for r in rs: P('| ' + ' | '.join(str(x) for x in r) + ' |')
    P()
P('# Tabuľky cielených testov v0.2.9 (analyze3.py)\n')
P('Nastavenie: koeficient zjazdu bŕzd 6, 5 Tour/sezónu, etapy Rookie 3 / Amateur–Pro 4 / Elite 5, zníženie opotrebovania pri L10 ×0,65, životnosť podľa schválených cieľov (kapacita prekalibrovaná na koeficient 6), 2 000 manažérov × 12 sezón, predikcia = očakávané opotrebovanie známej etapy ×1,3 (bez náhodného šumu), starostlivý manažér (výmena pred Tour pri rezerve 1,1). „Mid“ = ručná výmena kusu medzi etapami, ak zostávajúca životnosť < 1,3 × očakávaná spotreba nasledujúcej etapy.\n')
P('## V1. Základ: vybavenie primerané lige (bez / s výmenou medzi etapami)\n')
rs = []
for lg in LG:
    for mid in (False, True):
        x = sel(group='B', league=lg, midReplace=mid)
        rs.append([LGN[lg], 'áno' if mid else 'nie', f1(x['serv']), f2(x['repl']), f2(x['mid']), pc(x['dnf']), pc(x['dnfW']), pc(x['dnfL'])] + [f1(v) for v in x['life']])
table(['Liga', 'Mid', 'Servisov/sez.', 'Výmen/sez.', 'z toho medzi etapami', 'DNF', 'opotrebovanie', 'životnosť'] + [f'Vek {CN[c]} (Tour)' for c in COMP], rs)
P('## V2. Brzdy L1/L2 v Rookie (koeficient zjazdu 6)\n')
rs = []
for lv in (1, 2):
    x = sel(group='R', lv=lv)
    rs.append([f'L{lv}', f1(x['serv']), f2(x['repl']), pc(x['dnf']), pc(x['wB'][3]), pc(x['dnfL'])])
table(['Všetky komponenty', 'Servisov/sez.', 'Výmen/sez.', 'DNF', 'z toho brzdy (opotr.)', 'DNF životnosť'], rs)
P('## V3. Vybavenie z nižších líg po postupe (starostlivý manažér; bez/s výmenou medzi etapami)\n')
rs = []
for lg in LG[1:]:
    for x in sorted([x for x in rows if x['c']['group'] == 'P' and x['c']['league'] == lg], key=lambda x: (x['c']['lv'], x['c']['midReplace'])):
        rs.append([LGN[lg], f"L{x['c']['lv']}", 'áno' if x['c']['midReplace'] else 'nie', f1(x['serv']), f2(x['repl']), f2(x['mid']), pc(x['dnf']), pc(x['dnfW']), pc(x['dnfL'])])
table(['Liga', 'Úroveň vybavenia', 'Mid', 'Servisov/sez.', 'Výmen/sez.', 'z toho medzi etapami', 'DNF', 'opotrebovanie', 'životnosť'], rs)
P('## V4. Nastaviteľná hranica opotrebovania + predikčná ochrana (ligový strop, mid áno)\n')
rs = []
for lg in LG:
    b = sel(group='B', league=lg, midReplace=True)
    rs.append([LGN[lg], 'len predikcia', f1(b['serv']), f1(b['visits']), pc(b['dnf'])])
    for th in (80, 70, 60, 50, 40):
        x = sel(group='T', league=lg, theta=th); rs.append([LGN[lg], f'hranica {th} % + predikcia', f1(x['serv']), f1(x['visits']), pc(x['dnf'])])
table(['Liga', 'Nastavenie', 'Servisov/sez.', 'Návštev servisu', 'DNF'], rs)
P('## V5. Mechanik pri finálnych bonusoch (20/20/35 % pri 100 %), ligový strop, predikcia, mid áno\n')
rs = []
for lg in LG[1:]:
    for em, nm in (('none', 'bez'), ('50', '50 %'), ('100', '100 %')):
        x = sel(group='M', league=lg, exp=em)
        rs.append([LGN[lg], nm, f1(x['serv']), f2(x['repl']), f2(x['fail']), pc(x['dnf'])] + [f1(v) for v in x['life']])
table(['Liga', 'Mechanik', 'Servisov/sez.', 'Výmen/sez.', 'Porúch/sez.', 'DNF'] + [f'Vek {CN[c]} (Tour)' for c in COMP], rs)
open('/home/claude/cycling-manager/docs/sim-bicykel/tabulky_v029.md', 'w', encoding='utf-8').write('\n'.join(md))
json.dump([dict(c=x['c'], dnf=x['dnf']) for x in rows], open('/tmp/simw3/summary.json', 'w'))
print('OK', len(rows))
