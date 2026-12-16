"""Doplnkové konfigurácie: G8 (ciele opotrebovania ×0,5 / ×0,7) a G4b (mechanik pri auto servise 40 %) -> /tmp/simw/jobs_x{0,1}.jsonl"""
import json
L = ['rookie','amateur','continental','pro','elite']; cf = []
def add(**k):
    b = dict(N=3000, seasons=6, levels='cap', life='medium', wearL10=0.65, policy='pretour'); b.update(k); b['id'] = f"x{len(cf):04d}"; cf.append(b)
for ws in (0.5, 0.7):
    for lg in L:
        for pol, th in (('pretour',None),('auto',40),('auto',50),('auto',60),('auto',70)): add(group='G8', league=lg, wearScale=ws, policy=pol, **({'theta':th} if th else {}))
PRE = {'M0':(0,0,0),'M2':(.20,.20,.35),'M3':(.30,.30,.50)}
for lg in L[1:]:
    for nm,(t,p,f) in PRE.items():
        add(group='G4b', league=lg, policy='auto', theta=40, mech=dict(t=t,p=p,f=f,c0=1), preset=nm, expmode='real')
        if nm != 'M0': add(group='G4b', league=lg, policy='auto', theta=40, mech=dict(t=t,p=p,f=f,expFixed=100), preset=nm, expmode='100')
for i in range(2):
    open(f'/tmp/simw/jobs_x{i}.jsonl','w').write(''.join(json.dumps(c)+'\n' for c in cf[i::2]))
print(len(cf))
