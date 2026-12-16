"""Generátor konfigurácií pre wear.ts -> /tmp/simw/jobs_{0,1}.jsonl (rozdelené na 2 procesy)."""
import json, itertools
L = ['rookie','amateur','continental','pro','elite']
cfgs = []
def add(**k):
    base = dict(N=3000, seasons=6, levels='cap', life='medium', wearL10=0.65, policy='pretour')
    base.update(k); base['id'] = f"c{len(cfgs):04d}"; cfgs.append(base)
POL = [('none',None),('pretour',None),('stage',None)] + [('auto',t) for t in (30,40,50,60,70,80,90)]
for lv in ('cap','one'):                                    # G1 politiky servisu
    for lg in L:
        for pol, th in POL: add(group='G1', league=lg, levels=lv, policy=pol, **({'theta':th} if th else {}))
for lg in L:                                                # G2 varianty zníženia opotrebovania pri vyšších úrovniach
    for w in (1.0,0.8,0.65,0.5):
        for pol, th in (('pretour',None),('auto',60)): add(group='G2', league=lg, wearL10=w, policy=pol, **({'theta':th} if th else {}))
for lg in L:                                                # G3 životnosť
    for life in ('short','medium','long'):
        for lv in ('cap','one'): add(group='G3', league=lg, life=life, levels=lv, policy='auto', theta=60)
for lg in ('rookie','elite'):                               # G3b životnosť podľa úrovne a kombinácie úrovní (dlhý horizont)
    for life in ('short','medium','long'):
        for l in range(1,11): add(group='G3b', league=lg, life=life, levels=[l]*5, policy='auto', theta=60, N=1000, seasons=24)
        for combo in ([1,10,10,10,10],[10,1,1,1,1],[10,10,1,1,1],[1,1,10,10,1],[5,5,5,5,5],[1,1,1,1,10],[10,10,10,10,1]):
            add(group='G3c', league=lg, life=life, levels=combo, policy='auto', theta=60, N=1000, seasons=24)
PRE = {'M0':(0,0,0),'M1':(.10,.10,.20),'M2':(.20,.20,.35),'M3':(.30,.30,.50),'T30':(.30,0,0),'P30':(0,.30,0),'F50':(0,0,.50)}
for lg in L[1:]:                                            # G4 mechanik
    for nm,(t,p,f) in PRE.items():
        add(group='G4', league=lg, policy='auto', theta=60, mech=dict(t=t,p=p,f=f,c0=1), preset=nm, expmode='real')
        add(group='G4', league=lg, policy='auto', theta=60, mech=dict(t=t,p=p,f=f,expFixed=100), preset=nm, expmode='100')
    for e in (0,25,50,75): add(group='G4', league=lg, policy='auto', theta=60, mech=dict(t=.30,p=.30,f=.50,expFixed=e), preset='M3', expmode=str(e))
    for c0 in (3,5): add(group='G4', league=lg, policy='auto', theta=60, mech=dict(t=.30,p=.30,f=.50,c0=c0), preset='M3', expmode=f'real_c0={c0}')
    add(group='G4', league=lg, policy='pretour', mech=dict(t=.30,p=.30,f=.50,c0=1), preset='M3', expmode='real')
    add(group='G4', league=lg, policy='pretour', preset='M0', expmode='real')
for lg in L:                                                # G5 rám raz za sezónu
    for fm in ('km','season'):
        for th in (60,70,80): add(group='G5', league=lg, frameMode=fm, policy='auto', theta=th)
for lg in L:                                                # G6 citlivosť na riziko porúch
    for fb in (0.005,0.01,0.02):
        for pol,th in (('pretour',None),('auto',60)): add(group='G6', league=lg, failBase=fb, policy=pol, **({'theta':th} if th else {}))
for i in range(2):
    with open(f'/tmp/simw/jobs_{i}.jsonl','w') as f:
        for c in cfgs[i::2]: f.write(json.dumps(c)+'\n')
print(len(cfgs),'konfigurácií')
