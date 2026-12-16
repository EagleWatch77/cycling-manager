"""v0.2.9: cielené testy -> /tmp/simw3/jobs_{0,1}.jsonl (spúšťať s BRAKE_DESC=6 LIFE_CAL=life_cal_bd6.json)"""
import json, os
os.makedirs('/tmp/simw3', exist_ok=True)
L = ['rookie','amateur','continental','pro','elite']; CAP = dict(zip(L,[2,4,6,8,10])); cf = []
def add(group, **k):
    b = dict(N=2000, seasons=12, levels='cap', wearL10=0.65, policy='predict', predM=1.3, steady=True, tours=5, group=group); b.update(k); b['id'] = f"{group}_{len(cf):04d}"; cf.append(b)
M = dict(t=.20, p=.20, f=.35)
for lg in L:                                   # B: základ (vybavenie primerané lige)
    add('B', league=lg, midReplace=False); add('B', league=lg, midReplace=True)
for lv in (1, 2):                              # R: Rookie L1/L2
    add('R', league='rookie', levels=[lv]*5, lv=lv, midReplace=True)
PROMO = {'amateur': (1, 2), 'continental': (1, 2, 4), 'pro': (1, 4, 6), 'elite': (1, 6, 8)}
for lg, lvs in PROMO.items():                  # P: vybavenie z nižších líg (po postupe)
    for lv in lvs:
        for mid in (False, True): add('P', league=lg, levels=[lv]*5, lv=lv, midReplace=mid)
for lg in L:                                   # T: nastaviteľná hranica + predikcia
    for th in (40, 50, 60, 70, 80): add('T', league=lg, theta=th, midReplace=True)
for lg in L[1:]:                               # M: mechanik pri finálnych parametroch
    for em, mech in (('none', None), ('50', dict(M, expFixed=50)), ('100', dict(M, expFixed=100))):
        add('M', league=lg, exp=em, midReplace=True, **({'mech': mech} if mech else {}))
for i in range(2):
    open(f'/tmp/simw3/jobs_{i}.jsonl','w').write(''.join(json.dumps(c)+'\n' for c in cf[i::2]))
print(len(cf))
