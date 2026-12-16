# Tabuľky cielených testov v0.2.9 (analyze3.py)

Nastavenie: koeficient zjazdu bŕzd 6, 5 Tour/sezónu, etapy Rookie 3 / Amateur–Pro 4 / Elite 5, zníženie opotrebovania pri L10 ×0,65, životnosť podľa schválených cieľov (kapacita prekalibrovaná na koeficient 6), 2 000 manažérov × 12 sezón, predikcia = očakávané opotrebovanie známej etapy ×1,3 (bez náhodného šumu), starostlivý manažér (výmena pred Tour pri rezerve 1,1). „Mid“ = ručná výmena kusu medzi etapami, ak zostávajúca životnosť < 1,3 × očakávaná spotreba nasledujúcej etapy.

## V1. Základ: vybavenie primerané lige (bez / s výmenou medzi etapami)

| Liga | Mid | Servisov/sez. | Výmen/sez. | z toho medzi etapami | DNF | opotrebovanie | životnosť | Vek Rám (Tour) | Vek Kolesá (Tour) | Vek Plášte (Tour) | Vek Brzdy (Tour) | Vek Pohon (Tour) |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| Rookie | nie | 12,2 | 10,49 | 0,00 | 0,4 % | 0,1 % | 0,3 % | 6,4 | 5,0 | 1,0 | 2,2 | 3,0 |
| Rookie | áno | 12,1 | 10,57 | 0,25 | 0,1 % | 0,1 % | 0,0 % | 6,3 | 5,0 | 1,0 | 2,1 | 3,0 |
| Amateur | nie | 17,3 | 9,88 | 0,00 | 0,2 % | 0,0 % | 0,2 % | 6,7 | 5,3 | 1,1 | 2,1 | 3,2 |
| Amateur | áno | 17,3 | 9,91 | 0,13 | 0,0 % | 0,0 % | 0,0 % | 6,7 | 5,3 | 1,1 | 2,1 | 3,2 |
| Continental | nie | 15,9 | 9,51 | 0,00 | 0,2 % | 0,0 % | 0,2 % | 7,1 | 5,7 | 1,1 | 2,2 | 3,5 |
| Continental | áno | 15,9 | 9,53 | 0,08 | 0,0 % | 0,0 % | 0,0 % | 7,1 | 5,7 | 1,1 | 2,2 | 3,5 |
| Pro | nie | 14,7 | 9,02 | 0,00 | 0,3 % | 0,0 % | 0,3 % | 7,5 | 6,0 | 1,2 | 2,3 | 3,7 |
| Pro | áno | 14,7 | 9,05 | 0,16 | 0,0 % | 0,0 % | 0,0 % | 7,5 | 6,0 | 1,2 | 2,3 | 3,7 |
| Elite | nie | 15,8 | 8,71 | 0,00 | 0,2 % | 0,0 % | 0,2 % | 7,9 | 6,3 | 1,2 | 2,4 | 4,0 |
| Elite | áno | 15,8 | 8,72 | 0,05 | 0,0 % | 0,0 % | 0,0 % | 7,9 | 6,3 | 1,2 | 2,4 | 4,0 |

## V2. Brzdy L1/L2 v Rookie (koeficient zjazdu 6)

| Všetky komponenty | Servisov/sez. | Výmen/sez. | DNF | z toho brzdy (opotr.) | DNF životnosť |
|---|---|---|---|---|---|
| L1 | 10,9 | 12,41 | 0,5 % | 0,5 % | 0,0 % |
| L2 | 12,1 | 10,57 | 0,1 % | 0,1 % | 0,0 % |

## V3. Vybavenie z nižších líg po postupe (starostlivý manažér; bez/s výmenou medzi etapami)

| Liga | Úroveň vybavenia | Mid | Servisov/sez. | Výmen/sez. | z toho medzi etapami | DNF | opotrebovanie | životnosť |
|---|---|---|---|---|---|---|---|---|
| Amateur | L1 | nie | 16,4 | 14,34 | 0,00 | 38,1 % | 0,5 % | 37,6 % |
| Amateur | L1 | áno | 15,3 | 17,06 | 3,56 | 0,8 % | 0,8 % | 0,0 % |
| Amateur | L2 | nie | 16,7 | 12,86 | 0,00 | 36,2 % | 0,1 % | 36,1 % |
| Amateur | L2 | áno | 16,5 | 14,87 | 2,54 | 0,1 % | 0,1 % | 0,0 % |
| Continental | L1 | nie | 16,4 | 14,34 | 0,00 | 38,1 % | 0,5 % | 37,6 % |
| Continental | L1 | áno | 15,3 | 17,06 | 3,56 | 0,8 % | 0,8 % | 0,0 % |
| Continental | L2 | nie | 16,7 | 12,86 | 0,00 | 36,2 % | 0,1 % | 36,1 % |
| Continental | L2 | áno | 16,5 | 14,87 | 2,54 | 0,1 % | 0,1 % | 0,0 % |
| Continental | L4 | nie | 17,3 | 9,88 | 0,00 | 0,2 % | 0,0 % | 0,2 % |
| Continental | L4 | áno | 17,3 | 9,91 | 0,13 | 0,0 % | 0,0 % | 0,0 % |
| Pro | L1 | nie | 16,4 | 14,34 | 0,00 | 38,1 % | 0,5 % | 37,6 % |
| Pro | L1 | áno | 15,3 | 17,06 | 3,56 | 0,8 % | 0,8 % | 0,0 % |
| Pro | L4 | nie | 17,3 | 9,88 | 0,00 | 0,2 % | 0,0 % | 0,2 % |
| Pro | L4 | áno | 17,3 | 9,91 | 0,13 | 0,0 % | 0,0 % | 0,0 % |
| Pro | L6 | nie | 15,9 | 9,51 | 0,00 | 0,2 % | 0,0 % | 0,2 % |
| Pro | L6 | áno | 15,9 | 9,53 | 0,08 | 0,0 % | 0,0 % | 0,0 % |
| Elite | L1 | nie | 16,3 | 15,54 | 0,00 | 58,9 % | 0,4 % | 58,4 % |
| Elite | L1 | áno | 17,3 | 19,99 | 5,01 | 0,8 % | 0,8 % | 0,0 % |
| Elite | L6 | nie | 18,0 | 10,57 | 0,00 | 1,1 % | 0,0 % | 1,1 % |
| Elite | L6 | áno | 18,1 | 10,80 | 0,43 | 0,0 % | 0,0 % | 0,0 % |
| Elite | L8 | nie | 17,0 | 10,14 | 0,00 | 0,2 % | 0,0 % | 0,2 % |
| Elite | L8 | áno | 17,0 | 10,19 | 0,14 | 0,0 % | 0,0 % | 0,0 % |

## V4. Nastaviteľná hranica opotrebovania + predikčná ochrana (ligový strop, mid áno)

| Liga | Nastavenie | Servisov/sez. | Návštev servisu | DNF |
|---|---|---|---|---|
| Rookie | len predikcia | 12,1 | 8,0 | 0,1 % |
| Rookie | hranica 80 % + predikcia | 12,7 | 8,7 | 0,1 % |
| Rookie | hranica 70 % + predikcia | 14,7 | 8,9 | 0,1 % |
| Rookie | hranica 60 % + predikcia | 17,1 | 9,3 | 0,1 % |
| Rookie | hranica 50 % + predikcia | 19,1 | 9,4 | 0,1 % |
| Rookie | hranica 40 % + predikcia | 22,9 | 9,5 | 0,1 % |
| Amateur | len predikcia | 17,3 | 10,2 | 0,0 % |
| Amateur | hranica 80 % + predikcia | 17,5 | 10,7 | 0,0 % |
| Amateur | hranica 70 % + predikcia | 19,0 | 11,4 | 0,0 % |
| Amateur | hranica 60 % + predikcia | 22,7 | 11,7 | 0,0 % |
| Amateur | hranica 50 % + predikcia | 25,1 | 12,2 | 0,0 % |
| Amateur | hranica 40 % + predikcia | 30,0 | 12,7 | 0,0 % |
| Continental | len predikcia | 15,9 | 9,9 | 0,0 % |
| Continental | hranica 80 % + predikcia | 16,1 | 10,2 | 0,0 % |
| Continental | hranica 70 % + predikcia | 16,8 | 10,7 | 0,0 % |
| Continental | hranica 60 % + predikcia | 19,7 | 11,4 | 0,0 % |
| Continental | hranica 50 % + predikcia | 23,8 | 11,8 | 0,0 % |
| Continental | hranica 40 % + predikcia | 27,7 | 12,8 | 0,0 % |
| Pro | len predikcia | 14,7 | 9,0 | 0,0 % |
| Pro | hranica 80 % + predikcia | 14,9 | 9,3 | 0,0 % |
| Pro | hranica 70 % + predikcia | 15,8 | 10,0 | 0,0 % |
| Pro | hranica 60 % + predikcia | 17,4 | 10,7 | 0,0 % |
| Pro | hranica 50 % + predikcia | 22,0 | 11,6 | 0,0 % |
| Pro | hranica 40 % + predikcia | 24,8 | 12,4 | 0,0 % |
| Elite | len predikcia | 15,8 | 10,3 | 0,0 % |
| Elite | hranica 80 % + predikcia | 16,3 | 10,7 | 0,0 % |
| Elite | hranica 70 % + predikcia | 17,9 | 11,7 | 0,0 % |
| Elite | hranica 60 % + predikcia | 19,7 | 11,9 | 0,0 % |
| Elite | hranica 50 % + predikcia | 23,4 | 13,1 | 0,0 % |
| Elite | hranica 40 % + predikcia | 29,5 | 14,3 | 0,0 % |

## V5. Mechanik pri finálnych bonusoch (20/20/35 % pri 100 %), ligový strop, predikcia, mid áno

| Liga | Mechanik | Servisov/sez. | Výmen/sez. | Porúch/sez. | DNF | Vek Rám (Tour) | Vek Kolesá (Tour) | Vek Plášte (Tour) | Vek Brzdy (Tour) | Vek Pohon (Tour) |
|---|---|---|---|---|---|---|---|---|---|---|
| Amateur | bez | 17,3 | 9,91 | 1,68 | 0,0 % | 6,7 | 5,3 | 1,1 | 2,1 | 3,2 |
| Amateur | 50 % | 16,0 | 8,92 | 1,38 | 0,0 % | 7,5 | 5,9 | 1,2 | 2,3 | 3,7 |
| Amateur | 100 % | 14,7 | 7,86 | 1,10 | 0,0 % | 8,4 | 6,7 | 1,3 | 2,7 | 4,1 |
| Continental | bez | 15,9 | 9,53 | 1,67 | 0,0 % | 7,1 | 5,7 | 1,1 | 2,2 | 3,5 |
| Continental | 50 % | 15,0 | 8,42 | 1,38 | 0,0 % | 7,9 | 6,3 | 1,2 | 2,5 | 3,9 |
| Continental | 100 % | 13,2 | 7,25 | 1,10 | 0,0 % | 8,9 | 7,1 | 1,5 | 2,8 | 4,6 |
| Pro | bez | 14,7 | 9,05 | 1,67 | 0,0 % | 7,5 | 6,0 | 1,2 | 2,3 | 3,7 |
| Pro | 50 % | 13,6 | 8,10 | 1,38 | 0,0 % | 8,4 | 6,7 | 1,3 | 2,7 | 4,1 |
| Pro | 100 % | 11,2 | 6,79 | 1,12 | 0,0 % | 9,4 | 7,6 | 1,6 | 3,1 | 4,7 |
| Elite | bez | 15,8 | 8,72 | 1,95 | 0,0 % | 7,9 | 6,3 | 1,2 | 2,4 | 4,0 |
| Elite | 50 % | 13,4 | 7,42 | 1,67 | 0,0 % | 8,8 | 7,1 | 1,4 | 2,7 | 4,6 |
| Elite | 100 % | 11,0 | 6,55 | 1,33 | 0,0 % | 9,8 | 8,0 | 1,6 | 3,2 | 5,1 |
