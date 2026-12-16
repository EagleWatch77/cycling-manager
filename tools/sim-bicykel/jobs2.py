"""v0.2.8: konfigurácie -> /tmp/simw2/jobs_{0,1}.jsonl  (N=2000 manažérov x 12 sezón, 5 Tour/sezónu, ustálený stav)"""
import json, os
os.makedirs('/tmp/simw2', exist_ok=True)
L = ['rookie','amateur','continental','pro','elite']; CAP = dict(zip(L,[2,4,6,8,10])); cf = []
def add(group, **k):
    b = dict(N=2000, seasons=12, levels='cap', wearL10=0.65, policy='predict', steady=True, tours=5, group=group); b.update(k); b['id'] = f"{group}_{len(cf):04d}"; cf.append(b)
M = dict(t=.20, p=.20, f=.35)
for lg in L:                                                     # A: politiky bez mechanika
    add('A', league=lg, policy='pretour'); add('A', league=lg, policy='stage')
    for th in (30,40,50,60,70): add('A', league=lg, policy='auto', theta=th)
    for pm in (1.2,1.3,1.4): add('A', league=lg, policy='predict', predM=pm)
for lg in L:                                                     # B: mechanik
    if lg == 'rookie': continue
    for pol in ({'policy':'predict','predM':1.3}, {'policy':'auto','theta':40}):
        add('B', league=lg, exp='none', **pol)
        add('B', league=lg, exp='50', mech=dict(M, expFixed=50), **pol)
        add('B', league=lg, exp='100', mech=dict(M, expFixed=100), **pol)
        add('B', league=lg, exp='real', mech=dict(M, c0=1), **pol)
for lg in L:                                                     # C: úrovne 1..strop (všetky komponenty rovnaká úroveň)
    for lv in range(1, CAP[lg]+1): add('C', league=lg, levels=[lv]*5, lv=lv)
    add('C0', league=lg, levels='one', steady=False, lv=1)       # nový manažér: všetko nové L1
for lg in L:                                                     # D: pravidlo výmeny
    for rm in (0.5, 1.0, 1.1, 1.25): add('D', league=lg, replMargin=rm)
for lg in L:                                                     # G: zníženie opotrebovania pri L10
    for w in (1.0, 0.8, 0.65, 0.5): add('G', league=lg, wearL10=w)
for i in range(2):
    open(f'/tmp/simw2/jobs_{i}.jsonl','w').write(''.join(json.dumps(c)+'\n' for c in cf[i::2]))
print(len(cf))
