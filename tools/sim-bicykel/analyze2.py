#!/usr/bin/env python3
"""v0.2.8 – tabuľky a grafy z /tmp/simw2/out_*.jsonl + /tmp/simw2/params.json -> docs/sim-bicykel/tabulky_v028.md, results_v028.json, graf6..graf9."""
import json, glob, os
import numpy as np
import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt

OUT = '/home/claude/cycling-manager/docs/sim-bicykel'
LG = ['rookie', 'amateur', 'continental', 'pro', 'elite']
LGN = dict(rookie='Rookie', amateur='Amateur', continental='Continental', pro='Pro', elite='Elite')
CAP = dict(rookie=2, amateur=4, continental=6, pro=8, elite=10)
COMP = ['frame', 'wheels', 'tires', 'brakes', 'drivetrain']
CN = dict(frame='Rám', wheels='Kolesá', tires='Plášte', brakes='Brzdy', drivetrain='Pohon')
COL = ['#0d9488', '#d97706', '#3a566f', '#dc2626', '#7c3aed']
PAR = json.load(open('/tmp/simw2/params.json'))
md, R = [], {}
P = lambda *a: md.append(' '.join(str(x) for x in a))
def table(head, rows):
    P('| ' + ' | '.join(head) + ' |'); P('|' + '|'.join(['---'] * len(head)) + '|')
    for r in rows: P('| ' + ' | '.join(str(x) for x in r) + ' |')
    P()
f1 = lambda x: f'{x:.1f}'.replace('.', ','); f2 = lambda x: f'{x:.2f}'.replace('.', ','); f0 = lambda x: f'{x:.0f}'
pc = lambda x: f'{x:.1f} %'.replace('.', ',')

rows = []
for fn in sorted(glob.glob('/tmp/simw2/out_*.jsonl')):
    for l in open(fn):
        d = json.loads(l); r = d['r']; c = d['cfg']; ms = r['managerSeasons']; nt = max(1, r['toursAttempted'])
        rows.append(dict(cfg=c, ms=ms,
            dnf=100 * r['dnf'] / nt, dnfW=100 * r['dnfTourWear'] / nt, dnfL=100 * r['dnfTourLife'] / nt,
            serv=[x / ms for x in r['services']], visits=r['serviceVisits'] / ms,
            repl=[x / ms for x in r['replacements']], fail=r['failures'] / ms,
            life=[r['lifeToursSum'][i] / r['lifeStagesN'][i] if r['lifeStagesN'][i] else None for i in range(5)],
            lifeKm=[r['lifeKm'][i] / r['lifeStagesN'][i] if r['lifeStagesN'][i] else None for i in range(5)],
            wB=[100 * v / nt for v in r['dnfWearBy']], lB=[100 * v / nt for v in r['dnfLifeBy']],
            exp=r['expSum'] / r['expN'] if r['expN'] else 0))
def sel(**k):
    out = [x for x in rows if all(x['cfg'].get(a) == b for a, b in k.items())]
    return out[0] if out else None
def sel_pol(group, lg, pol, **k):
    return sel(group=group, league=lg, **{**dict(policy=pol), **k})
S = lambda x: sum(x)

P('# Tabuľky simulácie bicyklov v0.2.8 (generované skriptom analyze2.py)\n')
P('Model: sezóna = 5 Tour, komponenty na úrovni ligového stropu (ak nie je uvedené inak), technické opotrebovanie podľa pôvodných cieľov 30/60/90/90/60 %, zníženie opotrebovania pri L10 na 0,65, kandidátske bonusy mechanika 20/20/35 % pri 100 % skúseností (lineárne podľa skúseností), 2 000 manažérov × 12 sezón na konfiguráciu, ustálený stav (kusy začínajú v náhodnom veku), rovnaké náhodné vstupy vo všetkých variantoch. Pozn.: „Tour“ je vždy Tour danej ligy (Rookie 3 etapy, Amateur–Pro 4, Elite 5 podľa kódu; Northern Crown a Silver Horizon majú v dátach len 3 etapy).\n')

# ───── T0 kalibrácia / záťaž
P('## T0. Záťaž Tour podľa ligy (štandardná Tour = Rookie, 3 etapy, priemer 5 Tour = 1,00)\n')
head = ['Liga', 'Priem. km Tour'] + [f'{CN[c]} (priem. / najnáročnejšia)' for c in COMP]
rws = []
for lg in LG:
    ld = PAR['load'][lg]; rws.append([LGN[lg], f0(np.mean(PAR['km'][lg]))] + [f"{f2(ld[i]['mean'])} / {f2(ld[i]['max'])}" for i in range(5)])
table(head, rws)
P('Technické opotrebovanie jednej Tour bez servisu na úrovni 1 (%, bez šumu) – Rookie, 3 etapy:\n')
table(['Tour', 'Rám', 'Kolesá', 'Plášte', 'Brzdy', 'Pohon'], [[PAR['tourNames'][i]] + [f0(x) for x in PAR['wear']['rookie'][i]] for i in range(5)])

# ───── T1 životnosť podľa úrovní
P('## T1. Životnosť komponentov podľa úrovne 1–10\n')
P('Kapacita životnosti je funkcia komponentu a jeho úrovne (nie ligy). Stĺpec „kapacita“ = v štandardných Tour (záťaž, ktorú kus unesie; 1 = Rookie 3-etapová Tour). Stĺpce líg = **skutočný priemerný vek kusu v Tour danej ligy** pri úrovni (bez mechanika, starostlivý manažér, politika `predict`) – úroveň vyššia než ligový strop v lige neexistuje („–“). Pri zostupe sa kus nahradí kusom nižšej úrovne so zachovanými percentami, takže „–“ je len pozn. o dostupnosti.\n')
for ci, c in enumerate(COMP):
    P(f'### {CN[c]}\n')
    rws = []
    for L in range(1, 11):
        row = [L, f2(PAR['caps'][ci][L - 1])]
        for lg in LG:
            if L > CAP[lg]: row.append('–'); continue
            x = sel(group='C', league=lg, lv=L)
            row.append(f1(x['life'][ci]) if x and x['life'][ci] else '—')
        rws.append(row)
    table(['Úroveň', 'Kapacita (štand. Tour)'] + [f'{LGN[l]} (Tour)' for l in LG], rws)
R['T1'] = {c: [[sel(group='C', league=lg, lv=L)['life'][ci] if L <= CAP[lg] and sel(group='C', league=lg, lv=L) else None for lg in LG] for L in range(1, 11)] for ci, c in enumerate(COMP)}

P('### T1b. Životnosť pri ligovom strope s mechanikom (priemerný vek kusu v Tour ligy)\n')
rws = []
for lg in LG:
    for em, nm in (('none', 'bez mechanika'), ('50', 'mechanik 50 %'), ('100', 'mechanik 100 %')):
        if lg == 'rookie' and em != 'none': continue
        x = sel(group='B', league=lg, policy='predict', exp=em) if lg != 'rookie' else sel(group='A', league=lg, policy='predict', predM=1.3)
        if x: rws.append([LGN[lg], nm] + [f1(v) if v else '—' for v in x['life']] + [f0(np.mean(PAR['km'][lg]) * x['life'][0] / 1) if x['life'][0] else '—'])
table(['Liga', 'Mechanik'] + [CN[c] + ' (Tour)' for c in COMP] + ['Rám (km)'], rws)
P('Cieľ (schválené): plášte ≈ 1, brzdy 2–3, pohon 3–5, kolesá 5–8, rám 6–10 Tour; najodolnejší kus s mechanikom ≈ 10 Tour (≈ 2 sezóny).\n')

# ───── T2 servisy a výmeny podľa ligy
P('## T2. Priemerný počet servisov a výmen komponentu za sezónu (5 Tour), ligový strop, bez mechanika\n')
P('Servis = jedna obnova technického stavu jedného komponentu (nie návšteva). Politika: automatický servis `predict` (komponent sa obnoví pred etapou, ak by ho očakávané opotrebovanie nasledujúcej etapy ×1,3 dostalo nad 100 %).\n')
rws = []
for lg in LG:
    x = sel(group='A', league=lg, policy='predict', predM=1.3)
    rws.append([LGN[lg]] + [f1(v) for v in x['serv']] + [f1(S(x['serv'])), f1(x['visits'])] + [f2(v) for v in x['repl']] + [f2(S(x['repl'])), f2(x['fail'])])
table(['Liga'] + [f'Servis {CN[c]}' for c in COMP] + ['Servisov spolu', 'Návštev servisu'] + [f'Výmen {CN[c]}' for c in COMP] + ['Výmen spolu', 'Porúch'], rws)
R['T2'] = {lg: dict(serv=sel(group='A', league=lg, policy='predict', predM=1.3)['serv'], repl=sel(group='A', league=lg, policy='predict', predM=1.3)['repl']) for lg in LG}

P('### T2b. Nový manažér (všetko nové L1, bez mechanika, `predict`) – prvé sezóny\n')
rws = []
for lg in LG:
    x = sel(group='C0', league=lg)
    if x: rws.append([LGN[lg]] + [f1(v) for v in x['serv']] + [f1(S(x['serv']))] + [f2(v) for v in x['repl']] + [f2(S(x['repl'])), pc(x['dnf'])])
table(['Liga'] + [f'Servis {CN[c]}' for c in COMP] + ['Servisov spolu'] + [f'Výmen {CN[c]}' for c in COMP] + ['Výmen spolu', 'DNF'], rws)
P('### T2c. Úroveň všetkých komponentov L1…strop – výmeny za sezónu (spolu) a DNF\n')
rws = []
for lg in LG:
    for L in range(1, CAP[lg] + 1):
        x = sel(group='C', league=lg, lv=L)
        if x: rws.append([LGN[lg], L, f1(S(x['serv'])), f2(S(x['repl'])), pc(x['dnf']), pc(x['dnfW']), pc(x['dnfL']), pc(x['wB'][3]), pc(max(x['lB']))])
table(['Liga', 'Úroveň', 'Servisov/sez.', 'Výmen/sez.', 'DNF spolu', 'z toho technické opotrebovanie', 'z toho životnosť', 'z toho brzdy (opotr.)', 'najčastejší komponent (životnosť)'], rws)

# ───── T3 mechanik
P('## T3. Bez mechanika vs. mechanik 50 % a 100 % skúseností (bonusy 20/20/35 % pri 100 %)\n')
P('„real“ = skutočný rast skúseností podľa simulácie trénera (najatý od 1. klubovej sezóny; priemerné skúsenosti v stĺpci).\n')
for pol, pn in (('predict', 'automatický servis `predict` (×1,3)'), ('auto', 'automatický servis podľa hranice 40 %')):
    P(f'### Politika: {pn}\n')
    rws = []
    for lg in LG[1:]:
        base = None
        for em, nm in (('none', 'bez mechanika'), ('50', '50 %'), ('100', '100 %'), ('real', 'real')):
            x = sel(group='B', league=lg, policy=pol, exp=em)
            if not x: continue
            if em == 'none': base = x
            d = lambda a, b: '—' if em == 'none' or not b else f'{100 * (a / b - 1):+.0f} %'.replace('.', ',')
            rws.append([LGN[lg], nm + (f' (ø {x["exp"]:.0f} %)' if em == 'real' else ''), f1(S(x['serv'])), d(S(x['serv']), S(base['serv'])), f2(S(x['repl'])), d(S(x['repl']), S(base['repl'])), f2(x['fail']), d(x['fail'], base['fail']), pc(x['dnf']), pc(x['dnfW']), pc(x['dnfL'])])
    table(['Liga', 'Mechanik', 'Servisov/sez.', 'Δ', 'Výmen/sez.', 'Δ', 'Porúch/sez.', 'Δ', 'DNF', 'technické opotr.', 'životnosť'], rws)
P('### T3b. Servisy a výmeny po komponentoch (predict ×1,3)\n')
rws = []
for lg in LG[1:]:
    for em, nm in (('none', 'bez'), ('50', '50 %'), ('100', '100 %')):
        x = sel(group='B', league=lg, policy='predict', exp=em)
        rws.append([LGN[lg], nm] + [f1(v) for v in x['serv']] + [f2(v) for v in x['repl']])
table(['Liga', 'Mechanik'] + [f'Servis {CN[c]}' for c in COMP] + [f'Výmen {CN[c]}' for c in COMP], rws)

# ───── T4 DNF
P('## T4. Pravdepodobnosť DNF: technické opotrebovanie vs. vyčerpanie životnosti (podiel Tour, bez mechanika, ligový strop)\n')
P('Súčet nemusí presne sedieť (jedna Tour má najviac jedno DNF; pripisuje sa príčine, ktorá nastala prvá).\n')
rws = []; pols = [('pretour', 'servis len pred Tour', {}), ('stage', 'servis všetkého medzi etapami', {}), ('auto', 'auto 30 %', dict(theta=30)), ('auto', 'auto 40 %', dict(theta=40)), ('auto', 'auto 50 %', dict(theta=50)), ('auto', 'auto 60 %', dict(theta=60)), ('auto', 'auto 70 %', dict(theta=70)), ('predict', 'predict ×1,2', dict(predM=1.2)), ('predict', 'predict ×1,3', dict(predM=1.3)), ('predict', 'predict ×1,4', dict(predM=1.4))]
for lg in LG:
    for pol, nm, k in pols:
        x = sel_pol('A', lg, pol, **k)
        if x: rws.append([LGN[lg], nm, pc(x['dnf']), pc(x['dnfW']), pc(x['dnfL']), f1(S(x['serv'])), f1(x['visits'])])
table(['Liga', 'Politika servisu', 'DNF spolu', 'technické opotrebovanie', 'vyčerpanie životnosti', 'Servisov/sez.', 'Návštev servisu/sez.'], rws)
R['T4'] = {f'{x["cfg"]["league"]}|{x["cfg"]["policy"]}|{x["cfg"].get("theta", x["cfg"].get("predM"))}': dict(dnf=x['dnf'], w=x['dnfW'], l=x['dnfL'], serv=S(x['serv'])) for x in rows if x['cfg']['group'] == 'A'}
P('### T4b. Pravidlo výmeny pred Tour (rezerva k očakávanej spotrebe životnosti nasledujúcej Tour; `predict` ×1,3, bez mechanika)\n')
rws = []
for lg in LG:
    for rm, nm in ((0.5, '0,5 (nedbalý: výmena až keď životnosť nestačí ani na polovicu)'), (1.0, '1,0 (bez rezervy)'), (1.1, '1,1 (starostlivý, základ)'), (1.25, '1,25 (opatrný)')):
        x = sel(group='D', league=lg, replMargin=rm)
        if x: rws.append([LGN[lg], nm, pc(x['dnf']), pc(x['dnfL']), f2(S(x['repl'])), f2(x['repl'][2] + x['repl'][3])])
table(['Liga', 'Rezerva pri výmene', 'DNF spolu', 'DNF z vyčerpania životnosti', 'Výmen/sez.', 'z toho plášte+brzdy'], rws)
P('### T4c. Zníženie technického opotrebovania na úrovni 10 (násobok oproti L1; ligový strop, `predict` ×1,3)\n')
rws = []
for lg in LG:
    for w in (1.0, 0.8, 0.65, 0.5):
        x = sel(group='G', league=lg, wearL10=w)
        if x: rws.append([LGN[lg], f2(w), f1(S(x['serv'])), pc(x['dnf']), f2(S(x['repl']))])
table(['Liga', 'Násobok pri L10', 'Servisov/sez.', 'DNF', 'Výmen/sez.'], rws)

# ───── T5 zostup
P('## T5. Zostup: zachovanie percent (príklad Pro L8 → Amateur L4, stredné opotrebenie)\n')
rws = []
for ci in (0, 2, 3):
    c8, c4 = PAR['caps'][ci][7], PAR['caps'][ci][3]
    for used in (25, 50, 75):
        rws.append([CN[COMP[ci]], f'{used} %', f'{100 - used} %', f2((1 - used / 100) * c8), f2((1 - used / 100) * c4), f'{100 - used} %'])
table(['Komponent', 'Spotrebované', 'Zostáva pred zostupom', 'Zostáva (štand. Tour) L8', 'Zostáva (štand. Tour) po L4', 'Zostáva po zostupe'], rws)
P('Technické opotrebovanie sa pri zostupe tiež zachová v percentách (komponent so 40 % opotrebovania ostane na 40 %).\n')

json.dump(dict(rows=[{k: v for k, v in x.items() if k != 'cfg'} | {'cfg': x['cfg']} for x in rows]), open(f'{OUT}/results_v028.json', 'w'), ensure_ascii=False)
open(f'{OUT}/tabulky_v028.md', 'w', encoding='utf-8').write('\n'.join(md))

# ───── grafy
plt.rcParams.update({'font.size': 9, 'axes.spines.top': False, 'axes.spines.right': False})
fig, ax = plt.subplots(1, 5, figsize=(15, 3.2))
for ci, c in enumerate(COMP):
    for j, lg in enumerate(LG):
        ys = [sel(group='C', league=lg, lv=L)['life'][ci] for L in range(1, CAP[lg] + 1) if sel(group='C', league=lg, lv=L)]
        ax[ci].plot(range(1, len(ys) + 1), ys, marker='o', ms=3, color=COL[j], label=LGN[lg])
    ax[ci].set_title(CN[c]); ax[ci].set_xlabel('úroveň'); ax[ci].set_ylim(bottom=0)
ax[0].set_ylabel('životnosť kusu (Tour ligy)'); ax[0].legend(fontsize=7)
plt.tight_layout(); plt.savefig(f'{OUT}/graf6_zivotnost_urovne.png', dpi=130); plt.close()

fig, ax = plt.subplots(1, 2, figsize=(11, 3.6)); w = .16
for ci, c in enumerate(COMP):
    ax[0].bar(np.arange(5) + (ci - 2) * w, [sel(group='A', league=lg, policy='predict', predM=1.3)['serv'][ci] for lg in LG], w, color=COL[ci], label=CN[c])
    ax[1].bar(np.arange(5) + (ci - 2) * w, [sel(group='A', league=lg, policy='predict', predM=1.3)['repl'][ci] for lg in LG], w, color=COL[ci], label=CN[c])
for a, t in zip(ax, ('Servisov komponentu za sezónu', 'Výmen komponentu za sezónu')): a.set_xticks(range(5)); a.set_xticklabels([LGN[l] for l in LG]); a.set_title(t)
ax[0].legend(fontsize=7); plt.tight_layout(); plt.savefig(f'{OUT}/graf7_servisy_vymeny.png', dpi=130); plt.close()

fig, ax = plt.subplots(1, 2, figsize=(11, 3.6))
for j, lg in enumerate(LG):
    pts = [(S(sel_pol('A', lg, 'auto', theta=t)['serv']), sel_pol('A', lg, 'auto', theta=t)['dnf']) for t in (30, 40, 50, 60, 70)]
    ax[0].plot([p[0] for p in pts], [p[1] for p in pts], marker='o', ms=3, color=COL[j], label=LGN[lg])
    q = sel_pol('A', lg, 'predict', predM=1.3); ax[0].scatter([S(q['serv'])], [q['dnf']], marker='*', s=90, color=COL[j], edgecolor='k', zorder=5)
ax[0].set_xlabel('servisov komponentov za sezónu (★ = predict ×1,3)'); ax[0].set_ylabel('DNF (% Tour)'); ax[0].set_title('Servis podľa hranice (čiara) vs predict'); ax[0].legend(fontsize=7); ax[0].set_ylim(0, 40)
for j, lg in enumerate(LG[1:]):
    ys = [S(sel(group='B', league=lg, policy='predict', exp=e)['serv']) for e in ('none', '50', '100')]
    ax[1].plot(['bez', '50 %', '100 %'], ys, marker='o', color=COL[j + 1], label=LGN[lg])
ax[1].set_title('Servisov za sezónu podľa skúseností mechanika'); ax[1].legend(fontsize=7)
plt.tight_layout(); plt.savefig(f'{OUT}/graf8_servis_mechanik.png', dpi=130); plt.close()
print('OK', len(rows), 'konfigurácií')
