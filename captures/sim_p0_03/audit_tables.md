<!-- AUTO:prereq -->
| 변형 | 정책 | 회차 수 | 시드 | 중복 없음 | 켜진 실험 (meta.json) | 제출 턴 | 검산 |
|---|---|---|---|---|---|---|---|
| A | simple | 60 | 0~59 | 예 | 전부 꺼짐 | 698 | 통과 |
| A | greedy | 60 | 0~59 | 예 | 전부 꺼짐 | 760 | 통과 |
| A | survival | 60 | 0~59 | 예 | 전부 꺼짐 | 1152 | 통과 |
| F_roles | simple | 60 | 0~59 | 예 | fusion_roles | 705 | 통과 |
| F_roles | greedy | 60 | 0~59 | 예 | fusion_roles | 755 | 통과 |
| F_roles | survival | 60 | 0~59 | 예 | fusion_roles | 1119 | 통과 |
| G_card_roles | simple | 60 | 0~59 | 예 | card_roles | 728 | 통과 |
| G_card_roles | greedy | 60 | 0~59 | 예 | card_roles | 748 | 통과 |
| G_card_roles | survival | 60 | 0~59 | 예 | card_roles | 1106 | 통과 |

A 회귀 대조 (`captures/sim_p0_03/baseline_check.json`): ok = `true`, 기대 키 180, 일치 180, 불일치 0, 원기록 누락 0, 새 실행 누락 0, 중복 0, 그 밖의 필드 차이 행 180.
<!-- /AUTO:prereq -->

<!-- AUTO:deal_pool -->
`GameData.DEAL_EXCLUDED_EFFECTS` = `["cleanse"]`, 실제 `deal_pool` = 12종 (meta.json).

| 카드 id | 원소 | 효과 | 제외 효과에 해당 | deal_pool 에 있음 | 배분 장수 (simple) | 배분 장수 (greedy) | 배분 장수 (survival) |
|---|---|---|---|---|---|---|---|
| fireball | fire | damage | 아니오 | 예 | 350 | 367 | 573 |
| flare | fire | damage | 아니오 | 예 | 354 | 386 | 579 |
| wave | water | damage | 아니오 | 예 | 359 | 378 | 578 |
| erosion | water | expose | 아니오 | 예 | 373 | 373 | 591 |
| gust | wind | damage | 아니오 | 예 | 361 | 399 | 607 |
| blade | wind | damage | 아니오 | 예 | 340 | 362 | 560 |
| wall | earth | guard | 아니오 | 예 | 320 | 368 | 554 |
| rock | earth | damage | 아니오 | 예 | 373 | 412 | 624 |
| heal | light | heal | 아니오 | 예 | 366 | 396 | 594 |
| purify | light | damage | 아니오 | 예 | 352 | 378 | 565 |
| mark | dark | expose | 아니오 | 예 | 314 | 371 | 535 |
| bolt | dark | damage | 아니오 | 예 | 326 | 370 | 552 |
<!-- /AUTO:deal_pool -->

<!-- AUTO:cards_simple -->
| 카드 id | 배분 | 배분 기회(장) | 선택 (선택/기회) | 개별 사용 (/기회) | 융합 재료 (/기회) | 실제 발동 (/선택) | 판정 |
|---|---|---|---|---|---|---|---|
| fireball | 배분됨 | 350 | 233/350 (66.6%) | 147/350 (42.0%) | 86/350 (24.6%) | 211/233 (90.6%) | - |
| flare | 배분됨 | 354 | 244/354 (68.9%) | 138/354 (39.0%) | 106/354 (29.9%) | 221/244 (90.6%) | - |
| wave | 배분됨 | 359 | 235/359 (65.5%) | 211/359 (58.8%) | 24/359 (6.7%) | 215/235 (91.5%) | - |
| erosion | 배분됨 | 373 | 264/373 (70.8%) | 234/373 (62.7%) | 30/373 (8.0%) | 230/264 (87.1%) | - |
| gust | 배분됨 | 361 | 244/361 (67.6%) | 200/361 (55.4%) | 44/361 (12.2%) | 219/244 (89.8%) | - |
| blade | 배분됨 | 340 | 218/340 (64.1%) | 176/340 (51.8%) | 42/340 (12.4%) | 201/218 (92.2%) | - |
| wall | 배분됨 | 320 | 207/320 (64.7%) | 154/320 (48.1%) | 53/320 (16.6%) | 185/207 (89.4%) | - |
| rock | 배분됨 | 373 | 234/373 (62.7%) | 185/373 (49.6%) | 49/373 (13.1%) | 212/234 (90.6%) | - |
| heal | 배분됨 | 366 | 253/366 (69.1%) | 228/366 (62.3%) | 25/366 (6.8%) | 229/253 (90.5%) | - |
| purify | 배분됨 | 352 | 239/352 (67.9%) | 216/352 (61.4%) | 23/352 (6.5%) | 218/239 (91.2%) | - |
| mark | 배분됨 | 314 | 203/314 (64.6%) | 188/314 (59.9%) | 15/314 (4.8%) | 183/203 (90.1%) | - |
| bolt | 배분됨 | 326 | 218/326 (66.9%) | 205/326 (62.9%) | 13/326 (4.0%) | 186/218 (85.3%) | - |
<!-- /AUTO:cards_simple -->

<!-- AUTO:fusions_simple -->
| 융합 id | 순서쌍 (앞 → 뒤) | 합법 기회(턴) | 선택 턴 (/기회) | 제출 점유 (제출/전체 융합) | 실제 발동 (/제출) | 판정 |
|---|---|---|---|---|---|---|
| fire_wind | fire → wind | 299 | 41/299 (13.7%) | 43/255 (16.9%) | 39/43 (90.7%) | - |
| wind_fire | wind → fire | 299 | 42/299 (14.0%) | 43/255 (16.9%) | 39/43 (90.7%) | - |
| water_earth | water → earth | 306 | 53/306 (17.3%) | 54/255 (21.2%) | 45/54 (83.3%) | - |
| dark_fire | dark → fire | 284 | 28/284 (9.9%) | 28/255 (11.0%) | 23/28 (82.1%) | 저선택 |
| fire_fire | fire → fire | 182 | 38/182 (20.9%) | 39/255 (15.3%) | 35/39 (89.7%) | - |
| earth_light | earth → light | 292 | 46/292 (15.8%) | 48/255 (18.8%) | 46/48 (95.8%) | - |
<!-- /AUTO:fusions_simple -->

<!-- AUTO:cards_greedy -->
| 카드 id | 배분 | 배분 기회(장) | 선택 (선택/기회) | 개별 사용 (/기회) | 융합 재료 (/기회) | 실제 발동 (/선택) | 판정 |
|---|---|---|---|---|---|---|---|
| fireball | 배분됨 | 367 | 323/367 (88.0%) | 35/367 (9.5%) | 288/367 (78.5%) | 313/323 (96.9%) | 집중 |
| flare | 배분됨 | 386 | 351/386 (90.9%) | 76/386 (19.7%) | 275/386 (71.2%) | 350/351 (99.7%) | 집중 |
| wave | 배분됨 | 378 | 197/378 (52.1%) | 175/378 (46.3%) | 22/378 (5.8%) | 182/197 (92.4%) | - |
| erosion | 배분됨 | 373 | 52/373 (13.9%) | 22/373 (5.9%) | 30/373 (8.0%) | 35/52 (67.3%) | 저선택 |
| gust | 배분됨 | 399 | 263/399 (65.9%) | 161/399 (40.4%) | 102/399 (25.6%) | 255/263 (97.0%) | - |
| blade | 배분됨 | 362 | 323/362 (89.2%) | 281/362 (77.6%) | 42/362 (11.6%) | 320/323 (99.1%) | 집중 |
| wall | 배분됨 | 368 | 291/368 (79.1%) | 233/368 (63.3%) | 58/368 (15.8%) | 291/291 (100.0%) | - |
| rock | 배분됨 | 412 | 355/412 (86.2%) | 275/412 (66.7%) | 80/412 (19.4%) | 349/355 (98.3%) | 집중 |
| heal | 배분됨 | 396 | 125/396 (31.6%) | 91/396 (23.0%) | 34/396 (8.6%) | 122/125 (97.6%) | - |
| purify | 배분됨 | 378 | 156/378 (41.3%) | 104/378 (27.5%) | 52/378 (13.8%) | 149/156 (95.5%) | - |
| mark | 배분됨 | 371 | 143/371 (38.5%) | 55/371 (14.8%) | 88/371 (23.7%) | 129/143 (90.2%) | - |
| bolt | 배분됨 | 370 | 299/370 (80.8%) | 254/370 (68.6%) | 45/370 (12.2%) | 287/299 (96.0%) | - |
<!-- /AUTO:cards_greedy -->

<!-- AUTO:fusions_greedy -->
| 융합 id | 순서쌍 (앞 → 뒤) | 합법 기회(턴) | 선택 턴 (/기회) | 제출 점유 (제출/전체 융합) | 실제 발동 (/제출) | 판정 |
|---|---|---|---|---|---|---|
| fire_wind | fire → wind | 315 | 0/315 (0.0%) | 0/558 (0.0%) | 0/0 (해당 없음) | 저선택 |
| wind_fire | wind → fire | 315 | 143/315 (45.4%) | 144/558 (25.8%) | 144/144 (100.0%) | - |
| water_earth | water → earth | 319 | 51/319 (16.0%) | 52/558 (9.3%) | 52/52 (100.0%) | - |
| dark_fire | dark → fire | 297 | 133/297 (44.8%) | 133/558 (23.8%) | 133/133 (100.0%) | - |
| fire_fire | fire → fire | 192 | 140/192 (72.9%) | 143/558 (25.6%) | 143/143 (100.0%) | - |
| earth_light | earth → light | 310 | 86/310 (27.7%) | 86/558 (15.4%) | 86/86 (100.0%) | - |
<!-- /AUTO:fusions_greedy -->

<!-- AUTO:cards_survival -->
| 카드 id | 배분 | 배분 기회(장) | 선택 (선택/기회) | 개별 사용 (/기회) | 융합 재료 (/기회) | 실제 발동 (/선택) | 판정 |
|---|---|---|---|---|---|---|---|
| fireball | 배분됨 | 573 | 343/573 (59.9%) | 34/573 (5.9%) | 309/573 (53.9%) | 338/343 (98.5%) | - |
| flare | 배분됨 | 579 | 374/579 (64.6%) | 98/579 (16.9%) | 276/579 (47.7%) | 369/374 (98.7%) | - |
| wave | 배분됨 | 578 | 138/578 (23.9%) | 116/578 (20.1%) | 22/578 (3.8%) | 131/138 (94.9%) | - |
| erosion | 배분됨 | 591 | 45/591 (7.6%) | 20/591 (3.4%) | 25/591 (4.2%) | 31/45 (68.9%) | 저선택 |
| gust | 배분됨 | 607 | 215/607 (35.4%) | 125/607 (20.6%) | 90/607 (14.8%) | 209/215 (97.2%) | - |
| blade | 배분됨 | 560 | 403/560 (72.0%) | 364/560 (65.0%) | 39/560 (7.0%) | 401/403 (99.5%) | - |
| wall | 배분됨 | 554 | 470/554 (84.8%) | 353/554 (63.7%) | 117/554 (21.1%) | 470/470 (100.0%) | - |
| rock | 배분됨 | 624 | 483/624 (77.4%) | 308/624 (49.4%) | 175/624 (28.0%) | 473/483 (97.9%) | - |
| heal | 배분됨 | 594 | 246/594 (41.4%) | 128/594 (21.5%) | 118/594 (19.9%) | 235/246 (95.5%) | - |
| purify | 배분됨 | 565 | 184/565 (32.6%) | 57/565 (10.1%) | 127/565 (22.5%) | 177/184 (96.2%) | - |
| mark | 배분됨 | 535 | 97/535 (18.1%) | 33/535 (6.2%) | 64/535 (12.0%) | 86/97 (88.7%) | 저선택 |
| bolt | 배분됨 | 552 | 246/552 (44.6%) | 218/552 (39.5%) | 28/552 (5.1%) | 240/246 (97.6%) | - |
<!-- /AUTO:cards_survival -->

<!-- AUTO:fusions_survival -->
| 융합 id | 순서쌍 (앞 → 뒤) | 합법 기회(턴) | 선택 턴 (/기회) | 제출 점유 (제출/전체 융합) | 실제 발동 (/제출) | 판정 |
|---|---|---|---|---|---|---|
| fire_wind | fire → wind | 485 | 0/485 (0.0%) | 0/695 (0.0%) | 0/0 (해당 없음) | 저선택 |
| wind_fire | wind → fire | 485 | 126/485 (26.0%) | 129/695 (18.6%) | 129/129 (100.0%) | - |
| water_earth | water → earth | 496 | 46/496 (9.3%) | 47/695 (6.8%) | 47/47 (100.0%) | 저선택 |
| dark_fire | dark → fire | 447 | 92/447 (20.6%) | 92/695 (13.2%) | 92/92 (100.0%) | - |
| fire_fire | fire → fire | 291 | 181/291 (62.2%) | 182/695 (26.2%) | 182/182 (100.0%) | - |
| earth_light | earth → light | 478 | 239/478 (50.0%) | 245/695 (35.3%) | 245/245 (100.0%) | 집중 |
<!-- /AUTO:fusions_survival -->

<!-- AUTO:flags -->
| 정책 | 종류 | id | 판정 | 분자/분모 |
|---|---|---|---|---|
| simple | 융합 | dark_fire | 저선택 | 기회 대비 28/284 (9.9%) |
| greedy | 카드 | fireball | 집중 | 323/367 (88.0%) |
| greedy | 카드 | flare | 집중 | 351/386 (90.9%) |
| greedy | 카드 | erosion | 저선택 | 52/373 (13.9%) |
| greedy | 카드 | blade | 집중 | 323/362 (89.2%) |
| greedy | 카드 | rock | 집중 | 355/412 (86.2%) |
| greedy | 융합 | fire_wind | 저선택 | 기회 대비 0/315 (0.0%) |
| survival | 카드 | erosion | 저선택 | 45/591 (7.6%) |
| survival | 카드 | mark | 저선택 | 97/535 (18.1%) |
| survival | 융합 | fire_wind | 저선택 | 기회 대비 0/485 (0.0%) |
| survival | 융합 | water_earth | 저선택 | 기회 대비 46/496 (9.3%) |
| survival | 융합 | earth_light | 집중 | 점유 245/695 (35.3%) |

탐색 정책(greedy·survival) 기준 저선택 카드: `erosion`, `mark`. 저선택 융합: `fire_wind`, `water_earth`.
<!-- /AUTO:flags -->

<!-- AUTO:turn_cards -->
| 정책 | 넣은 카드 X | 미선택 기회(장) | 비교 쌍 | 쌍: dominated | 쌍: equal | 쌍: tradeoff | 쌍: dominates | 기회별 최선: dominated | 기회별 최선: equal | 기회별 최선: tradeoff | 기회별 최선: dominates |
|---|---|---|---|---|---|---|---|---|---|---|---|
| simple | fireball | 117 | 357 | 59 | 90 | 105 | 103 | 4 | 28 | 17 | 67 |
| simple | flare | 110 | 361 | 12 | 64 | 119 | 166 | 3 | 16 | 5 | 85 |
| simple | wave | 124 | 360 | 116 | 78 | 81 | 85 | 7 | 28 | 28 | 55 |
| simple | erosion | 109 | 301 | 216 | 58 | 25 | 2 | 52 | 35 | 13 | 1 |
| simple | gust | 117 | 340 | 78 | 49 | 131 | 82 | 6 | 16 | 37 | 56 |
| simple | blade | 122 | 380 | 15 | 73 | 112 | 180 | 0 | 19 | 8 | 94 |
| simple | wall | 113 | 357 | 48 | 77 | 182 | 50 | 5 | 16 | 50 | 41 |
| simple | rock | 139 | 428 | 34 | 76 | 137 | 181 | 1 | 15 | 16 | 105 |
| simple | heal | 113 | 330 | 38 | 40 | 196 | 56 | 5 | 5 | 60 | 39 |
| simple | purify | 113 | 310 | 150 | 53 | 57 | 50 | 24 | 21 | 31 | 35 |
| simple | mark | 111 | 325 | 107 | 35 | 130 | 53 | 8 | 23 | 40 | 38 |
| simple | bolt | 108 | 329 | 20 | 43 | 106 | 160 | 0 | 16 | 5 | 85 |
| greedy | fireball | 44 | 128 | 64 | 25 | 37 | 2 | 10 | 15 | 13 | 2 |
| greedy | flare | 35 | 95 | 29 | 18 | 47 | 1 | 5 | 10 | 16 | 1 |
| greedy | wave | 181 | 409 | 253 | 69 | 87 | 0 | 58 | 42 | 62 | 0 |
| greedy | erosion | 321 | 836 | 636 | 22 | 177 | 1 | 193 | 19 | 89 | 1 |
| greedy | gust | 136 | 325 | 188 | 62 | 75 | 0 | 52 | 31 | 43 | 0 |
| greedy | blade | 39 | 69 | 16 | 24 | 28 | 1 | 4 | 14 | 16 | 1 |
| greedy | wall | 77 | 135 | 74 | 2 | 59 | 0 | 28 | 2 | 36 | 0 |
| greedy | rock | 57 | 113 | 48 | 39 | 26 | 0 | 11 | 23 | 17 | 0 |
| greedy | heal | 271 | 710 | 172 | 7 | 466 | 65 | 31 | 6 | 164 | 51 |
| greedy | purify | 222 | 523 | 361 | 59 | 103 | 0 | 92 | 37 | 78 | 0 |
| greedy | mark | 228 | 635 | 357 | 42 | 235 | 1 | 63 | 28 | 124 | 1 |
| greedy | bolt | 71 | 137 | 46 | 33 | 58 | 0 | 14 | 22 | 25 | 0 |
| survival | fireball | 230 | 794 | 138 | 23 | 613 | 20 | 8 | 7 | 200 | 8 |
| survival | flare | 205 | 691 | 51 | 24 | 601 | 15 | 4 | 3 | 180 | 9 |
| survival | wave | 440 | 1269 | 332 | 47 | 884 | 6 | 38 | 21 | 345 | 4 |
| survival | erosion | 546 | 1623 | 679 | 38 | 900 | 6 | 204 | 24 | 285 | 4 |
| survival | gust | 392 | 1247 | 309 | 45 | 887 | 6 | 23 | 22 | 330 | 3 |
| survival | blade | 157 | 476 | 13 | 14 | 436 | 13 | 3 | 6 | 135 | 4 |
| survival | wall | 84 | 160 | 79 | 8 | 72 | 1 | 27 | 3 | 41 | 1 |
| survival | rock | 141 | 389 | 62 | 30 | 291 | 6 | 9 | 13 | 105 | 3 |
| survival | heal | 348 | 1060 | 600 | 53 | 226 | 181 | 128 | 19 | 115 | 69 |
| survival | purify | 381 | 1110 | 341 | 58 | 694 | 17 | 39 | 37 | 282 | 6 |
| survival | mark | 438 | 1325 | 243 | 31 | 1048 | 3 | 48 | 19 | 343 | 3 |
| survival | bolt | 306 | 927 | 48 | 27 | 826 | 26 | 10 | 11 | 251 | 14 |
<!-- /AUTO:turn_cards -->

<!-- AUTO:turn_low_detail -->
**`erosion` 를 넣고 뺀 대상별** (규칙 A, 대체 계획 vs 실제 계획)

| 정책 | 뺀 대상 Y | 비교 쌍 | dominated | equal | tradeoff | dominates |
|---|---|---|---|---|---|---|
| simple | wave | 39 | 29 | 5 | 5 | 0 |
| simple | bolt | 37 | 27 | 9 | 1 | 0 |
| simple | heal | 32 | 24 | 7 | 1 | 0 |
| simple | purify | 29 | 22 | 3 | 4 | 0 |
| simple | rock | 28 | 16 | 5 | 7 | 0 |
| simple | mark | 27 | 21 | 6 | 0 | 0 |
| simple | blade | 24 | 12 | 6 | 6 | 0 |
| simple | wall | 24 | 15 | 7 | 0 | 2 |
| simple | flare | 21 | 17 | 4 | 0 | 0 |
| simple | gust | 21 | 17 | 3 | 1 | 0 |
| simple | fireball | 19 | 16 | 3 | 0 | 0 |
| greedy | (guard) | 120 | 99 | 0 | 21 | 0 |
| greedy | rock | 111 | 87 | 3 | 21 | 0 |
| greedy | blade | 102 | 70 | 0 | 32 | 0 |
| greedy | wave | 99 | 72 | 6 | 21 | 0 |
| greedy | bolt | 98 | 68 | 5 | 24 | 1 |
| greedy | wall | 77 | 61 | 0 | 16 | 0 |
| greedy | gust | 69 | 42 | 2 | 25 | 0 |
| greedy | purify | 64 | 56 | 0 | 8 | 0 |
| greedy | flare | 31 | 27 | 0 | 4 | 0 |
| greedy | heal | 24 | 21 | 0 | 3 | 0 |
| greedy | mark | 24 | 19 | 5 | 0 | 0 |
| greedy | fireball | 17 | 14 | 1 | 2 | 0 |
| survival | (guard) | 813 | 251 | 6 | 551 | 5 |
| survival | blade | 151 | 70 | 0 | 81 | 0 |
| survival | rock | 147 | 88 | 6 | 53 | 0 |
| survival | wall | 144 | 61 | 1 | 81 | 1 |
| survival | bolt | 97 | 52 | 6 | 39 | 0 |
| survival | gust | 67 | 30 | 3 | 34 | 0 |
| survival | wave | 57 | 42 | 2 | 13 | 0 |
| survival | heal | 45 | 17 | 5 | 23 | 0 |
| survival | flare | 37 | 22 | 4 | 11 | 0 |
| survival | purify | 31 | 24 | 1 | 6 | 0 |
| survival | fireball | 20 | 12 | 0 | 8 | 0 |
| survival | mark | 14 | 10 | 4 | 0 | 0 |

**`erosion` 적용 조건별** (armor>expose = 적 고정 방어가 현재 노출보다 큼, x_weak = X 원소가 적의 약점)

| 정책 | 조건 | 비교 쌍 | dominated | equal | tradeoff | dominates |
|---|---|---|---|---|---|---|
| simple | armor<=expose,x_not_weak | 179 | 130 | 43 | 6 | 0 |
| simple | armor<=expose,x_weak | 81 | 66 | 14 | 1 | 0 |
| simple | armor>expose,x_not_weak | 41 | 20 | 1 | 18 | 2 |
| greedy | armor<=expose,x_not_weak | 417 | 386 | 8 | 23 | 0 |
| greedy | armor<=expose,x_weak | 180 | 167 | 7 | 6 | 0 |
| greedy | armor>expose,x_not_weak | 221 | 81 | 6 | 133 | 1 |
| greedy | armor>expose,x_weak | 18 | 2 | 1 | 15 | 0 |
| survival | armor<=expose,x_not_weak | 411 | 374 | 17 | 20 | 0 |
| survival | armor<=expose,x_weak | 228 | 221 | 5 | 2 | 0 |
| survival | armor>expose,x_not_weak | 936 | 80 | 16 | 834 | 6 |
| survival | armor>expose,x_weak | 48 | 4 | 0 | 44 | 0 |

**`erosion` 적·등급별**

| 정책 | 적|등급 | 비교 쌍 | dominated | equal | tradeoff | dominates |
|---|---|---|---|---|---|---|
| simple | abyss_wraith|elite | 16 | 9 | 2 | 3 | 2 |
| simple | abyss_wraith|normal | 60 | 45 | 13 | 2 | 0 |
| simple | flame_beast|elite | 8 | 8 | 0 | 0 | 0 |
| simple | flame_beast|normal | 73 | 58 | 14 | 1 | 0 |
| simple | lava_golem|boss | 42 | 28 | 5 | 9 | 0 |
| simple | undead_knight|elite | 29 | 19 | 3 | 7 | 0 |
| simple | undead_knight|normal | 73 | 49 | 21 | 3 | 0 |
| greedy | abyss_wraith|elite | 55 | 11 | 0 | 44 | 0 |
| greedy | abyss_wraith|normal | 133 | 123 | 3 | 7 | 0 |
| greedy | flame_beast|elite | 18 | 2 | 1 | 15 | 0 |
| greedy | flame_beast|normal | 180 | 167 | 7 | 6 | 0 |
| greedy | lava_golem|boss | 281 | 201 | 5 | 74 | 1 |
| greedy | undead_knight|elite | 38 | 9 | 3 | 26 | 0 |
| greedy | undead_knight|normal | 131 | 123 | 3 | 5 | 0 |
| survival | abyss_wraith|elite | 79 | 9 | 2 | 68 | 0 |
| survival | abyss_wraith|normal | 145 | 132 | 6 | 7 | 0 |
| survival | flame_beast|elite | 50 | 6 | 0 | 44 | 0 |
| survival | flame_beast|normal | 226 | 219 | 5 | 2 | 0 |
| survival | lava_golem|boss | 886 | 156 | 12 | 712 | 6 |
| survival | undead_knight|elite | 71 | 11 | 2 | 58 | 0 |
| survival | undead_knight|normal | 166 | 146 | 11 | 9 | 0 |

**`mark` 를 넣고 뺀 대상별** (규칙 A, 대체 계획 vs 실제 계획)

| 정책 | 뺀 대상 Y | 비교 쌍 | dominated | equal | tradeoff | dominates |
|---|---|---|---|---|---|---|
| simple | erosion | 49 | 0 | 9 | 0 | 40 |
| simple | heal | 42 | 9 | 4 | 27 | 2 |
| simple | wave | 38 | 14 | 3 | 21 | 0 |
| simple | flare | 29 | 12 | 3 | 14 | 0 |
| simple | gust | 27 | 13 | 2 | 11 | 1 |
| simple | purify | 27 | 14 | 2 | 9 | 2 |
| simple | wall | 25 | 1 | 3 | 14 | 7 |
| simple | blade | 24 | 9 | 1 | 13 | 1 |
| simple | bolt | 23 | 14 | 4 | 5 | 0 |
| simple | rock | 23 | 11 | 3 | 9 | 0 |
| simple | fireball | 18 | 10 | 1 | 7 | 0 |
| greedy | (guard) | 89 | 58 | 0 | 31 | 0 |
| greedy | bolt | 86 | 59 | 6 | 21 | 0 |
| greedy | blade | 81 | 44 | 2 | 35 | 0 |
| greedy | rock | 74 | 51 | 4 | 19 | 0 |
| greedy | wall | 69 | 25 | 0 | 44 | 0 |
| greedy | wave | 66 | 26 | 11 | 29 | 0 |
| greedy | gust | 64 | 38 | 3 | 22 | 1 |
| greedy | purify | 44 | 20 | 8 | 16 | 0 |
| greedy | heal | 36 | 25 | 1 | 10 | 0 |
| greedy | flare | 18 | 10 | 0 | 8 | 0 |
| greedy | erosion | 6 | 0 | 6 | 0 | 0 |
| greedy | fireball | 2 | 1 | 1 | 0 | 0 |
| survival | (guard) | 680 | 23 | 2 | 655 | 0 |
| survival | blade | 138 | 37 | 2 | 99 | 0 |
| survival | wall | 112 | 13 | 0 | 98 | 1 |
| survival | rock | 100 | 49 | 5 | 46 | 0 |
| survival | bolt | 73 | 48 | 4 | 21 | 0 |
| survival | heal | 58 | 17 | 1 | 40 | 0 |
| survival | wave | 53 | 20 | 2 | 31 | 0 |
| survival | gust | 47 | 13 | 3 | 29 | 2 |
| survival | flare | 29 | 10 | 0 | 19 | 0 |
| survival | purify | 27 | 13 | 6 | 8 | 0 |
| survival | erosion | 5 | 0 | 5 | 0 | 0 |
| survival | fireball | 3 | 0 | 1 | 2 | 0 |

**`mark` 적용 조건별** (armor>expose = 적 고정 방어가 현재 노출보다 큼, x_weak = X 원소가 적의 약점)

| 정책 | 조건 | 비교 쌍 | dominated | equal | tradeoff | dominates |
|---|---|---|---|---|---|---|
| simple | armor<=expose,x_not_weak | 273 | 102 | 29 | 99 | 43 |
| simple | armor>expose,x_not_weak | 52 | 5 | 6 | 31 | 10 |
| greedy | armor<=expose,x_not_weak | 476 | 307 | 30 | 139 | 0 |
| greedy | armor>expose,x_not_weak | 159 | 50 | 12 | 96 | 1 |
| survival | armor<=expose,x_not_weak | 553 | 210 | 21 | 321 | 1 |
| survival | armor>expose,x_not_weak | 772 | 33 | 10 | 727 | 2 |

**`mark` 적·등급별**

| 정책 | 적|등급 | 비교 쌍 | dominated | equal | tradeoff | dominates |
|---|---|---|---|---|---|---|
| simple | abyss_wraith|elite | 18 | 5 | 4 | 7 | 2 |
| simple | abyss_wraith|normal | 90 | 27 | 8 | 42 | 13 |
| simple | flame_beast|elite | 4 | 4 | 0 | 0 | 0 |
| simple | flame_beast|normal | 68 | 32 | 9 | 19 | 8 |
| simple | lava_golem|boss | 54 | 6 | 7 | 25 | 16 |
| simple | undead_knight|elite | 21 | 5 | 3 | 10 | 3 |
| simple | undead_knight|normal | 70 | 28 | 4 | 27 | 11 |
| greedy | abyss_wraith|elite | 44 | 12 | 4 | 27 | 1 |
| greedy | abyss_wraith|normal | 120 | 65 | 9 | 46 | 0 |
| greedy | flame_beast|elite | 21 | 5 | 2 | 14 | 0 |
| greedy | flame_beast|normal | 93 | 58 | 8 | 27 | 0 |
| greedy | lava_golem|boss | 210 | 123 | 9 | 78 | 0 |
| greedy | undead_knight|elite | 27 | 8 | 1 | 18 | 0 |
| greedy | undead_knight|normal | 120 | 86 | 9 | 25 | 0 |
| survival | abyss_wraith|elite | 53 | 12 | 1 | 40 | 0 |
| survival | abyss_wraith|normal | 144 | 69 | 9 | 66 | 0 |
| survival | flame_beast|elite | 64 | 6 | 0 | 58 | 0 |
| survival | flame_beast|normal | 165 | 53 | 4 | 107 | 1 |
| survival | lava_golem|boss | 724 | 45 | 6 | 671 | 2 |
| survival | undead_knight|elite | 39 | 5 | 4 | 30 | 0 |
| survival | undead_knight|normal | 136 | 53 | 7 | 76 | 0 |

**개별 사용한 카드를 기본 방어로 바꿨을 때** (규칙 A. dominates/equal = 그 카드가 기본 방어보다 나은 점이 없었던 턴)

| 정책 | 개별 사용 카드 | 비교 쌍 | 기본 방어가 dominated | 기본 방어가 equal | 기본 방어가 tradeoff | 기본 방어가 dominates |
|---|---|---|---|---|---|---|
| simple | fireball | 147 | 34 | 19 | 91 | 3 |
| simple | flare | 138 | 39 | 13 | 80 | 6 |
| simple | wave | 211 | 46 | 23 | 135 | 7 |
| simple | erosion | 234 | 5 | 81 | 15 | 133 |
| simple | gust | 200 | 51 | 28 | 114 | 7 |
| simple | blade | 176 | 31 | 17 | 122 | 6 |
| simple | wall | 154 | 100 | 54 | 0 | 0 |
| simple | rock | 185 | 42 | 24 | 112 | 7 |
| simple | heal | 228 | 181 | 34 | 0 | 13 |
| simple | purify | 216 | 35 | 26 | 149 | 6 |
| simple | mark | 188 | 33 | 23 | 119 | 13 |
| simple | bolt | 205 | 51 | 40 | 109 | 5 |
| greedy | fireball | 35 | 14 | 10 | 11 | 0 |
| greedy | flare | 76 | 46 | 1 | 29 | 0 |
| greedy | wave | 175 | 68 | 19 | 88 | 0 |
| greedy | erosion | 22 | 1 | 19 | 2 | 0 |
| greedy | gust | 161 | 47 | 12 | 102 | 0 |
| greedy | blade | 281 | 83 | 4 | 194 | 0 |
| greedy | wall | 233 | 221 | 11 | 1 | 0 |
| greedy | rock | 275 | 89 | 9 | 177 | 0 |
| greedy | heal | 91 | 87 | 4 | 0 | 0 |
| greedy | purify | 104 | 37 | 9 | 58 | 0 |
| greedy | mark | 55 | 8 | 18 | 29 | 0 |
| greedy | bolt | 254 | 86 | 19 | 149 | 0 |
| survival | fireball | 34 | 19 | 5 | 10 | 0 |
| survival | flare | 98 | 67 | 8 | 23 | 0 |
| survival | wave | 116 | 74 | 9 | 33 | 0 |
| survival | erosion | 20 | 4 | 15 | 1 | 0 |
| survival | gust | 125 | 62 | 9 | 53 | 1 |
| survival | blade | 364 | 181 | 2 | 180 | 1 |
| survival | wall | 353 | 327 | 18 | 8 | 0 |
| survival | rock | 308 | 132 | 16 | 160 | 0 |
| survival | heal | 128 | 113 | 15 | 0 | 0 |
| survival | purify | 57 | 29 | 9 | 19 | 0 |
| survival | mark | 33 | 8 | 12 | 13 | 0 |
| survival | bolt | 218 | 134 | 13 | 71 | 0 |
<!-- /AUTO:turn_low_detail -->

<!-- AUTO:turn_fusions -->
| 정책 | 융합 F | 제출한 융합 | 풀면 dominated | 풀면 equal | 풀면 tradeoff | 풀면 dominates | 합법인데 미제출(턴) | 넣으면(최선) dominated | 넣으면(최선) equal | 넣으면(최선) tradeoff | 넣으면(최선) dominates |
|---|---|---|---|---|---|---|---|---|---|---|---|
| simple | fire_wind | 43 | 12 | 13 | 8 | 10 | 258 | 24 | 48 | 87 | 99 |
| simple | wind_fire | 43 | 11 | 10 | 16 | 6 | 257 | 3 | 47 | 79 | 128 |
| simple | water_earth | 54 | 11 | 12 | 22 | 9 | 253 | 22 | 44 | 113 | 74 |
| simple | dark_fire | 28 | 9 | 12 | 6 | 1 | 256 | 9 | 38 | 56 | 153 |
| simple | fire_fire | 39 | 8 | 8 | 18 | 5 | 144 | 5 | 32 | 30 | 77 |
| simple | earth_light | 48 | 2 | 4 | 26 | 16 | 246 | 13 | 5 | 168 | 60 |
| greedy | fire_wind | 0 | 0 | 0 | 0 | 0 | 315 | 122 | 58 | 135 | 0 |
| greedy | wind_fire | 144 | 70 | 19 | 55 | 0 | 172 | 41 | 31 | 100 | 0 |
| greedy | water_earth | 52 | 25 | 5 | 22 | 0 | 268 | 90 | 25 | 153 | 0 |
| greedy | dark_fire | 133 | 75 | 7 | 47 | 4 | 164 | 24 | 48 | 92 | 0 |
| greedy | fire_fire | 143 | 29 | 26 | 88 | 0 | 52 | 16 | 8 | 28 | 0 |
| greedy | earth_light | 86 | 26 | 0 | 59 | 1 | 224 | 35 | 3 | 185 | 1 |
| survival | fire_wind | 0 | 0 | 0 | 0 | 0 | 485 | 113 | 46 | 320 | 6 |
| survival | wind_fire | 129 | 69 | 17 | 42 | 1 | 359 | 45 | 17 | 290 | 7 |
| survival | water_earth | 47 | 37 | 1 | 9 | 0 | 450 | 57 | 21 | 369 | 3 |
| survival | dark_fire | 92 | 68 | 9 | 15 | 0 | 355 | 30 | 45 | 275 | 5 |
| survival | fire_fire | 182 | 32 | 25 | 125 | 0 | 110 | 12 | 5 | 89 | 4 |
| survival | earth_light | 245 | 51 | 1 | 193 | 0 | 239 | 46 | 21 | 158 | 14 |

**제출한 융합의 두 슬롯 순서를 뒤집어 다른 레시피가 되는 경우** (규칙 A)

| 정책 | 제출 → 뒤집은 레시피 | 비교 쌍 | 뒤집으면 dominated | 뒤집으면 equal | 뒤집으면 tradeoff | 뒤집으면 dominates |
|---|---|---|---|---|---|---|
| simple | fire_wind → wind_fire | 43 | 0 | 18 | 0 | 25 |
| simple | wind_fire → fire_wind | 43 | 29 | 14 | 0 | 0 |
| greedy | wind_fire → fire_wind | 144 | 112 | 32 | 0 | 0 |
| survival | wind_fire → fire_wind | 129 | 96 | 33 | 0 | 0 |
<!-- /AUTO:turn_fusions -->

<!-- AUTO:examples -->
- **sub `erosion>bolt` → 대체 계획이 `dominated`** (정책 greedy, 평가 규칙 A, 시드 0, 전투 1, 누적 턴 1; 출처 `captures/sim_p0_03/turn_cmp/A__greedy__rules_A.examples.jsonl`)
  - 상태: 손패 `flare, blade, erosion, bolt, flare, mark`, 적 flame_beast(fire, normal) HP 94·방어 0·공격 보정 0·이번 턴 공격 [0, 15, 0, 18], 내 HP 96/120·방어 0, 노출 0·화상 1·저주 0, 유물 [], 강화 {}, 슬롯 예산 4, 두 계획 합법 예
  - 실제 계획: bolt / blade / [flare+flare → fire_fire] → 결과 victory, 적 HP -94(남은 0), 내 HP -11(남은 85), 유효 노출 0(노출 0)·화상 0·저주 0, 쓰지 못한 방어 0
  - 대체 계획: erosion / blade / [flare+flare → fire_fire] → 결과 ongoing, 적 HP -81(남은 13), 내 HP -29(남은 67), 유효 노출 0(노출 6)·화상 1·저주 0, 쓰지 못한 방어 0
- **sub `erosion>bolt` → 대체 계획이 `tradeoff`** (정책 greedy, 평가 규칙 A, 시드 1, 전투 3, 누적 턴 5; 출처 `captures/sim_p0_03/turn_cmp/A__greedy__rules_A.examples.jsonl`)
  - 상태: 손패 `bolt, erosion, blade, mark, heal, heal`, 적 abyss_wraith(wind, elite) HP 221·방어 3·공격 보정 4·이번 턴 공격 [0, 0, 29, 0], 내 HP 116/120·방어 0, 노출 0·화상 0·저주 0, 유물 ["aether_crystal"], 강화 {}, 슬롯 예산 4, 두 계획 합법 예
  - 실제 계획: bolt / blade / 기본 방어 / heal → 결과 ongoing, 적 HP -43(남은 178), 내 HP +1(남은 117), 유효 노출 0(노출 0)·화상 0·저주 0, 쓰지 못한 방어 0
  - 대체 계획: erosion / blade / 기본 방어 / heal → 결과 ongoing, 적 HP -23(남은 198), 내 HP +1(남은 117), 유효 노출 3(노출 6)·화상 0·저주 0, 쓰지 못한 방어 0
- **sub `erosion>wall` → 대체 계획이 `dominates`** (정책 simple, 평가 규칙 A, 시드 46, 전투 3, 누적 턴 9; 출처 `captures/sim_p0_03/turn_cmp/A__simple__rules_A.examples.jsonl`)
  - 상태: 손패 `rock, wall, bolt, wall, erosion, bolt`, 적 abyss_wraith(wind, elite) HP 147·방어 3·공격 보정 4·이번 턴 공격 [14, 0, 0, 19], 내 HP 24/120·방어 0, 노출 0·화상 0·저주 0, 유물 ["storm_crown"], 강화 {}, 슬롯 예산 4, 두 계획 합법 예
  - 실제 계획: rock / wall / bolt / wall → 결과 ongoing, 적 HP -38(남은 109), 내 HP -10(남은 14), 유효 노출 0(노출 0)·화상 0·저주 1, 쓰지 못한 방어 33
  - 대체 계획: rock / erosion / bolt / wall → 결과 ongoing, 적 HP -41(남은 106), 내 HP -10(남은 14), 유효 노출 3(노출 6)·화상 0·저주 1, 쓰지 못한 방어 7
- **guard `erosion` → 대체 계획이 `dominates`** (정책 simple, 평가 규칙 A, 시드 0, 전투 1, 누적 턴 1; 출처 `captures/sim_p0_03/turn_cmp/A__simple__rules_A.examples.jsonl`)
  - 상태: 손패 `flare, blade, erosion, bolt, flare, mark`, 적 flame_beast(fire, normal) HP 111·방어 0·공격 보정 0·이번 턴 공격 [0, 15, 0, 18], 내 HP 92/120·방어 0, 노출 0·화상 1·저주 0, 유물 [], 강화 {}, 슬롯 예산 4, 두 계획 합법 예
  - 실제 계획: [flare+blade → fire_wind] / erosion / bolt → 결과 ongoing, 적 HP -72(남은 39), 내 HP -33(남은 59), 유효 노출 0(노출 6)·화상 1·저주 1, 쓰지 못한 방어 0
  - 대체 계획: [flare+blade → fire_wind] / 기본 방어 / bolt → 결과 ongoing, 적 HP -72(남은 39), 내 HP -23(남은 69), 유효 노출 0(노출 0)·화상 1·저주 1, 쓰지 못한 방어 0
- **sub `mark>bolt` → 대체 계획이 `dominated`** (정책 greedy, 평가 규칙 A, 시드 0, 전투 1, 누적 턴 1; 출처 `captures/sim_p0_03/turn_cmp/A__greedy__rules_A.examples.jsonl`)
  - 상태: 손패 `flare, blade, erosion, bolt, flare, mark`, 적 flame_beast(fire, normal) HP 94·방어 0·공격 보정 0·이번 턴 공격 [0, 15, 0, 18], 내 HP 96/120·방어 0, 노출 0·화상 1·저주 0, 유물 [], 강화 {}, 슬롯 예산 4, 두 계획 합법 예
  - 실제 계획: bolt / blade / [flare+flare → fire_fire] → 결과 victory, 적 HP -94(남은 0), 내 HP -11(남은 85), 유효 노출 0(노출 0)·화상 0·저주 0, 쓰지 못한 방어 0
  - 대체 계획: mark / blade / [flare+flare → fire_fire] → 결과 ongoing, 적 HP -85(남은 9), 내 HP -29(남은 67), 유효 노출 0(노출 8)·화상 1·저주 0, 쓰지 못한 방어 0
- **sub `mark>wall` → 대체 계획이 `tradeoff`** (정책 greedy, 평가 규칙 A, 시드 0, 전투 4, 누적 턴 8; 출처 `captures/sim_p0_03/turn_cmp/A__greedy__rules_A.examples.jsonl`)
  - 상태: 손패 `rock, erosion, rock, mark, gust, wall`, 적 lava_golem(earth, boss) HP 256·방어 8·공격 보정 0·이번 턴 공격 [15, 0, 25, 0], 내 HP 103/120·방어 0, 노출 0·화상 0·저주 0, 유물 ["stone_seal"], 강화 {}, 슬롯 예산 4, 두 계획 합법 예
  - 실제 계획: wall / [erosion+rock → water_earth] / rock → 결과 ongoing, 적 HP -54(남은 202), 내 HP -9(남은 94), 유효 노출 8(노출 8)·화상 0·저주 0, 쓰지 못한 방어 4
  - 대체 계획: mark / [erosion+rock → water_earth] / rock → 결과 ongoing, 적 HP -58(남은 198), 내 HP -40(남은 63), 유효 노출 8(노출 8)·화상 0·저주 0, 쓰지 못한 방어 4
- **sub `mark>erosion` → 대체 계획이 `dominates`** (정책 simple, 평가 규칙 A, 시드 0, 전투 1, 누적 턴 1; 출처 `captures/sim_p0_03/turn_cmp/A__simple__rules_A.examples.jsonl`)
  - 상태: 손패 `flare, blade, erosion, bolt, flare, mark`, 적 flame_beast(fire, normal) HP 111·방어 0·공격 보정 0·이번 턴 공격 [0, 15, 0, 18], 내 HP 92/120·방어 0, 노출 0·화상 1·저주 0, 유물 [], 강화 {}, 슬롯 예산 4, 두 계획 합법 예
  - 실제 계획: [flare+blade → fire_wind] / erosion / bolt → 결과 ongoing, 적 HP -72(남은 39), 내 HP -33(남은 59), 유효 노출 0(노출 6)·화상 1·저주 1, 쓰지 못한 방어 0
  - 대체 계획: [flare+blade → fire_wind] / mark / bolt → 결과 ongoing, 적 HP -76(남은 35), 내 HP -33(남은 59), 유효 노출 0(노출 8)·화상 1·저주 1, 쓰지 못한 방어 0
- **guard `mark` → 대체 계획이 `dominates`** (정책 simple, 평가 규칙 A, 시드 8, 전투 3, 누적 턴 10; 출처 `captures/sim_p0_03/turn_cmp/A__simple__rules_A.examples.jsonl`)
  - 상태: 손패 `gust, mark, wave, wall, fireball, blade`, 적 undead_knight(dark, normal) HP 37·방어 0·공격 보정 0·이번 턴 공격 [8, 0, 16, 0], 내 HP 19/120·방어 0, 노출 8·화상 0·저주 1, 유물 ["lucky_clover"], 강화 {}, 슬롯 예산 4, 두 계획 합법 예
  - 실제 계획: gust / mark / [wave+wall → water_earth] → 결과 defeat, 적 HP -20(남은 17), 내 HP -19(남은 0), 유효 노출 0(노출 8)·화상 0·저주 0, 쓰지 못한 방어 0
  - 대체 계획: gust / 기본 방어 / [wave+wall → water_earth] → 결과 victory, 적 HP -37(남은 0), 내 HP -10(남은 9), 유효 노출 0(노출 8)·화상 0·저주 0, 쓰지 못한 방어 0
- **reverse `wind_fire>fire_wind` → 대체 계획이 `dominated`** (정책 greedy, 평가 규칙 A, 시드 0, 전투 1, 누적 턴 0; 출처 `captures/sim_p0_03/turn_cmp/A__greedy__rules_A.examples.jsonl`)
  - 상태: 손패 `purify, fireball, flare, gust, purify, blade`, 적 flame_beast(fire, normal) HP 195·방어 0·공격 보정 0·이번 턴 공격 [10, 0, 18, 0], 내 HP 120/120·방어 0, 노출 0·화상 0·저주 0, 유물 [], 강화 {}, 슬롯 예산 4, 두 계획 합법 예
  - 실제 계획: blade / [gust+fireball → wind_fire] / flare → 결과 ongoing, 적 HP -101(남은 94), 내 HP -24(남은 96), 유효 노출 0(노출 0)·화상 1·저주 0, 쓰지 못한 방어 0
  - 대체 계획: blade / [fireball+gust → fire_wind] / flare → 결과 ongoing, 적 HP -97(남은 98), 내 HP -24(남은 96), 유효 노출 0(노출 0)·화상 1·저주 0, 쓰지 못한 방어 0
- **force `fire_wind` → 대체 계획이 `dominated`** (정책 greedy, 평가 규칙 A, 시드 0, 전투 1, 누적 턴 0; 출처 `captures/sim_p0_03/turn_cmp/A__greedy__rules_A.examples.jsonl`)
  - 상태: 손패 `purify, fireball, flare, gust, purify, blade`, 적 flame_beast(fire, normal) HP 195·방어 0·공격 보정 0·이번 턴 공격 [10, 0, 18, 0], 내 HP 120/120·방어 0, 노출 0·화상 0·저주 0, 유물 [], 강화 {}, 슬롯 예산 4, 두 계획 합법 예
  - 실제 계획: blade / [gust+fireball → wind_fire] / flare → 결과 ongoing, 적 HP -101(남은 94), 내 HP -24(남은 96), 유효 노출 0(노출 0)·화상 1·저주 0, 쓰지 못한 방어 0
  - 대체 계획: [fireball+gust → fire_wind] / blade / flare → 결과 ongoing, 적 HP -97(남은 98), 내 HP -24(남은 96), 유효 노출 0(노출 0)·화상 1·저주 0, 쓰지 못한 방어 0
- **force `fire_wind` → 대체 계획이 `tradeoff`** (정책 greedy, 평가 규칙 A, 시드 0, 전투 2, 누적 턴 2; 출처 `captures/sim_p0_03/turn_cmp/A__greedy__rules_A.examples.jsonl`)
  - 상태: 손패 `fireball, erosion, flare, heal, blade, mark`, 적 abyss_wraith(wind, normal) HP 170·방어 0·공격 보정 0·이번 턴 공격 [0, 0, 25, 0], 내 HP 85/120·방어 0, 노출 0·화상 0·저주 0, 유물 ["stone_seal"], 강화 {}, 슬롯 예산 4, 두 계획 합법 예
  - 실제 계획: [mark+flare → dark_fire] / [blade+fireball → wind_fire] → 결과 ongoing, 적 HP -117(남은 53), 내 HP -25(남은 60), 유효 노출 0(노출 0)·화상 0·저주 0, 쓰지 못한 방어 0
  - 대체 계획: [fireball+blade → fire_wind] / [mark+flare → dark_fire] → 결과 ongoing, 적 HP -107(남은 63), 내 HP -25(남은 60), 유효 노출 0(노출 0)·화상 0·저주 1, 쓰지 못한 방어 0
- **reverse `wind_fire>fire_wind` → 대체 계획이 `tradeoff`** (정책 greedy, 평가 규칙 F_roles, 시드 0, 전투 1, 누적 턴 0; 출처 `captures/sim_p0_03/turn_cmp/A__greedy__rules_F_roles.examples.jsonl`)
  - 상태: 손패 `purify, fireball, flare, gust, purify, blade`, 적 flame_beast(fire, normal) HP 195·방어 0·공격 보정 0·이번 턴 공격 [10, 0, 18, 0], 내 HP 120/120·방어 0, 노출 0·화상 0·저주 0, 유물 [], 강화 {}, 슬롯 예산 4, 두 계획 합법 예
  - 실제 계획: blade / [gust+fireball → wind_fire] / flare → 결과 ongoing, 적 HP -101(남은 94), 내 HP -24(남은 96), 유효 노출 0(노출 0)·화상 1·저주 0, 쓰지 못한 방어 0
  - 대체 계획: blade / [fireball+gust → fire_wind] / flare → 결과 ongoing, 적 HP -95(남은 100), 내 HP -16(남은 104), 유효 노출 0(노출 0)·화상 1·저주 0, 쓰지 못한 방어 0
- **force `water_earth` → 대체 계획이 `dominated`** (정책 greedy, 평가 규칙 A, 시드 0, 전투 3, 누적 턴 4; 출처 `captures/sim_p0_03/turn_cmp/A__greedy__rules_A.examples.jsonl`)
  - 상태: 손패 `erosion, purify, wall, wave, flare, rock`, 적 flame_beast(fire, normal) HP 195·방어 0·공격 보정 0·이번 턴 공격 [10, 0, 18, 0], 내 HP 90/120·방어 0, 노출 0·화상 0·저주 0, 유물 ["stone_seal"], 강화 {}, 슬롯 예산 4, 두 계획 합법 예
  - 실제 계획: wall / rock / flare / wave → 결과 ongoing, 적 HP -70(남은 125), 내 HP +0(남은 90), 유효 노출 0(노출 0)·화상 0·저주 0, 쓰지 못한 방어 7
  - 대체 계획: wall / [erosion+rock → water_earth] / wave → 결과 ongoing, 적 HP -62(남은 133), 내 HP +0(남은 90), 유효 노출 0(노출 8)·화상 0·저주 0, 쓰지 못한 방어 3
- **force `water_earth` → 대체 계획이 `tradeoff`** (정책 greedy, 평가 규칙 A, 시드 0, 전투 3, 누적 턴 4; 출처 `captures/sim_p0_03/turn_cmp/A__greedy__rules_A.examples.jsonl`)
  - 상태: 손패 `erosion, purify, wall, wave, flare, rock`, 적 flame_beast(fire, normal) HP 195·방어 0·공격 보정 0·이번 턴 공격 [10, 0, 18, 0], 내 HP 90/120·방어 0, 노출 0·화상 0·저주 0, 유물 ["stone_seal"], 강화 {}, 슬롯 예산 4, 두 계획 합법 예
  - 실제 계획: wall / rock / flare / wave → 결과 ongoing, 적 HP -70(남은 125), 내 HP +0(남은 90), 유효 노출 0(노출 0)·화상 0·저주 0, 쓰지 못한 방어 7
  - 대체 계획: [erosion+wall → water_earth] / flare / wave → 결과 ongoing, 적 HP -88(남은 107), 내 HP -28(남은 62), 유효 노출 0(노출 8)·화상 0·저주 0, 쓰지 못한 방어 0
- **sub `erosion>wall` → 대체 계획이 `tradeoff`** (정책 greedy, 평가 규칙 G_card_roles, 시드 0, 전투 3, 누적 턴 4; 출처 `captures/sim_p0_03/turn_cmp/A__greedy__rules_G_card_roles.examples.jsonl`)
  - 상태: 손패 `erosion, purify, wall, wave, flare, rock`, 적 flame_beast(fire, normal) HP 195·방어 0·공격 보정 0·이번 턴 공격 [10, 0, 18, 0], 내 HP 90/120·방어 0, 노출 0·화상 0·저주 0, 유물 ["stone_seal"], 강화 {}, 슬롯 예산 4, 두 계획 합법 예
  - 실제 계획: wall / rock / flare / wave → 결과 ongoing, 적 HP -70(남은 125), 내 HP +0(남은 90), 유효 노출 0(노출 0)·화상 0·저주 0, 쓰지 못한 방어 7
  - 대체 계획: erosion / rock / flare / wave → 결과 ongoing, 적 HP -85(남은 110), 내 HP -24(남은 66), 유효 노출 0(노출 6)·화상 0·저주 0, 쓰지 못한 방어 0
- **sub `erosion>heal` → 대체 계획이 `dominates`** (정책 greedy, 평가 규칙 G_card_roles, 시드 5, 전투 4, 누적 턴 12; 출처 `captures/sim_p0_03/turn_cmp/A__greedy__rules_G_card_roles.examples.jsonl`)
  - 상태: 손패 `blade, erosion, flare, heal, flare, erosion`, 적 lava_golem(earth, boss) HP 94·방어 8·공격 보정 0·이번 턴 공격 [0, 12, 0, 30], 내 HP 25/120·방어 0, 노출 8·화상 0·저주 0, 유물 ["fate_compass", "golden_scales", "life_chalice", "ritual_dagger"], 강화 {}, 슬롯 예산 4, 두 계획 합법 예
  - 실제 계획: flare / heal / flare / blade → 결과 ongoing, 적 HP -90(남은 4), 내 HP -24(남은 1), 유효 노출 8(노출 8)·화상 1·저주 0, 쓰지 못한 방어 0
  - 대체 계획: flare / erosion / flare / blade → 결과 victory, 적 HP -94(남은 0), 내 HP -6(남은 19), 유효 노출 0(노출 8)·화상 0·저주 0, 쓰지 못한 방어 0
- **sub `mark>wall` → 대체 계획이 `tradeoff`** (정책 greedy, 평가 규칙 G_card_roles, 시드 0, 전투 4, 누적 턴 8; 출처 `captures/sim_p0_03/turn_cmp/A__greedy__rules_G_card_roles.examples.jsonl`)
  - 상태: 손패 `rock, erosion, rock, mark, gust, wall`, 적 lava_golem(earth, boss) HP 256·방어 8·공격 보정 0·이번 턴 공격 [15, 0, 25, 0], 내 HP 103/120·방어 0, 노출 0·화상 0·저주 0, 유물 ["stone_seal"], 강화 {}, 슬롯 예산 4, 두 계획 합법 예
  - 실제 계획: wall / [erosion+rock → water_earth] / rock → 결과 ongoing, 적 HP -54(남은 202), 내 HP -9(남은 94), 유효 노출 8(노출 8)·화상 0·저주 0, 쓰지 못한 방어 4
  - 대체 계획: mark / [erosion+rock → water_earth] / rock → 결과 ongoing, 적 HP -58(남은 198), 내 HP -40(남은 63), 유효 노출 8(노출 8)·화상 0·저주 0, 쓰지 못한 방어 4
- **sub `mark>gust` → 대체 계획이 `dominates`** (정책 greedy, 평가 규칙 G_card_roles, 시드 31, 전투 3, 누적 턴 6; 출처 `captures/sim_p0_03/turn_cmp/A__greedy__rules_G_card_roles.examples.jsonl`)
  - 상태: 손패 `gust, mark, erosion, wave, bolt, gust`, 적 abyss_wraith(wind, elite) HP 147·방어 3·공격 보정 4·이번 턴 공격 [14, 0, 0, 19], 내 HP 120/120·방어 0, 노출 0·화상 0·저주 0, 유물 ["abyss_mirror", "ritual_dagger"], 강화 {}, 슬롯 예산 4, 두 계획 합법 예
  - 실제 계획: gust / bolt / wave / gust → 결과 ongoing, 적 HP -72(남은 75), 내 HP -29(남은 91), 유효 노출 0(노출 0)·화상 0·저주 0, 쓰지 못한 방어 0
  - 대체 계획: mark / bolt / wave / gust → 결과 ongoing, 적 HP -72(남은 75), 내 HP -29(남은 91), 유효 노출 3(노출 8)·화상 0·저주 0, 쓰지 못한 방어 0
<!-- /AUTO:examples -->

<!-- AUTO:cmp_runs -->
| 정책 | 변형 | 승률 (승/회차) | 전투 턴 (합/회차 = 평균) | 융합 사용률 (융합 있는 턴/제출 턴) | 전략 변화율 (변경/유효 비교) | 빌드 다양성 (고유 유물 조합/종료 회차) | A 대비 패→승 / 승→패 (시드 수) | 턴 수가 달라진 시드 / 공통 시드 |
|---|---|---|---|---|---|---|---|---|
| simple | A | 1/60 (1.7%) | 698/60 = 11.63 | 241/698 (34.5%) | 해당 없음 (탐색 없는 정책) | 57/60 (95.0%) | - | - |
| simple | F_roles | 1/60 (1.7%) | 705/60 = 11.75 | 244/705 (34.6%) | 해당 없음 (탐색 없는 정책) | 57/60 (95.0%) | 0 / 0 | 6 / 60 |
| simple | G_card_roles | 3/60 (5.0%) | 728/60 = 12.13 | 250/728 (34.3%) | 해당 없음 (탐색 없는 정책) | 58/60 (96.7%) | 2 / 0 | 30 / 60 |
| greedy | A | 55/60 (91.7%) | 760/60 = 12.67 | 495/760 (65.1%) | 614/760 (80.8%) | 59/60 (98.3%) | - | - |
| greedy | F_roles | 57/60 (95.0%) | 755/60 = 12.58 | 512/755 (67.8%) | 627/755 (83.0%) | 59/60 (98.3%) | 2 / 0 | 12 / 60 |
| greedy | G_card_roles | 55/60 (91.7%) | 748/60 = 12.47 | 470/748 (62.8%) | 611/748 (81.7%) | 59/60 (98.3%) | 1 / 1 | 15 / 60 |
| survival | A | 45/60 (75.0%) | 1152/60 = 19.20 | 594/1152 (51.6%) | 1054/1152 (91.5%) | 59/60 (98.3%) | - | - |
| survival | F_roles | 46/60 (76.7%) | 1119/60 = 18.65 | 646/1119 (57.7%) | 1010/1119 (90.3%) | 59/60 (98.3%) | 2 / 1 | 37 / 60 |
| survival | G_card_roles | 50/60 (83.3%) | 1106/60 = 18.43 | 574/1106 (51.9%) | 1009/1106 (91.2%) | 59/60 (98.3%) | 5 / 0 | 19 / 60 |
<!-- /AUTO:cmp_runs -->

<!-- AUTO:cmp_cards -->
| 정책 | 카드 id | A 선택 (선택/기회) | F_roles 선택 (선택/기회) | G_card_roles 선택 (선택/기회) |
|---|---|---|---|---|
| simple | fireball | 233/350 (66.6%) | 234/351 (66.7%) | 239/367 (65.1%) |
| simple | flare | 244/354 (68.9%) | 249/360 (69.2%) | 251/364 (69.0%) |
| simple | wave | 235/359 (65.5%) | 237/363 (65.3%) | 245/366 (66.9%) |
| simple | erosion | 264/373 (70.8%) | 268/378 (70.9%) | 265/379 (69.9%) |
| simple | gust | 244/361 (67.6%) | 246/366 (67.2%) | 247/368 (67.1%) |
| simple | blade | 218/340 (64.1%) | 219/341 (64.2%) | 233/357 (65.3%) |
| simple | wall | 207/320 (64.7%) | 208/321 (64.8%) | 226/347 (65.1%) |
| simple | rock | 234/373 (62.7%) | 234/375 (62.4%) | 255/398 (64.1%) |
| simple | heal | 253/366 (69.1%) | 256/370 (69.2%) | 269/388 (69.3%) |
| simple | purify | 239/352 (67.9%) | 242/355 (68.2%) | 247/366 (67.5%) |
| simple | mark | 203/314 (64.6%) | 207/319 (64.9%) | 214/333 (64.3%) |
| simple | bolt | 218/326 (66.9%) | 220/331 (66.5%) | 221/335 (66.0%) |
| greedy | fireball | 323/367 (88.0%) | 330/365 (90.4%) | 322/359 (89.7%) |
| greedy | flare | 351/386 (90.9%) | 354/383 (92.4%) | 340/376 (90.4%) |
| greedy | wave | 197/378 (52.1%) | 198/377 (52.5%) | 185/372 (49.7%) |
| greedy | erosion | 52/373 (13.9%) | 51/372 (13.7%) | 120/374 (32.1%) |
| greedy | gust | 263/399 (65.9%) | 271/395 (68.6%) | 255/392 (65.1%) |
| greedy | blade | 323/362 (89.2%) | 333/361 (92.2%) | 316/354 (89.3%) |
| greedy | wall | 291/368 (79.1%) | 286/364 (78.6%) | 284/364 (78.0%) |
| greedy | rock | 355/412 (86.2%) | 353/416 (84.9%) | 352/409 (86.1%) |
| greedy | heal | 125/396 (31.6%) | 118/387 (30.5%) | 119/390 (30.5%) |
| greedy | purify | 156/378 (41.3%) | 157/378 (41.5%) | 138/367 (37.6%) |
| greedy | mark | 143/371 (38.5%) | 139/364 (38.2%) | 126/365 (34.5%) |
| greedy | bolt | 299/370 (80.8%) | 292/368 (79.3%) | 298/366 (81.4%) |
| survival | fireball | 343/573 (59.9%) | 368/568 (64.8%) | 339/556 (61.0%) |
| survival | flare | 374/579 (64.6%) | 377/560 (67.3%) | 366/553 (66.2%) |
| survival | wave | 138/578 (23.9%) | 138/560 (24.6%) | 136/556 (24.5%) |
| survival | erosion | 45/591 (7.6%) | 50/571 (8.8%) | 87/560 (15.5%) |
| survival | gust | 215/607 (35.4%) | 261/587 (44.5%) | 212/588 (36.1%) |
| survival | blade | 403/560 (72.0%) | 397/545 (72.8%) | 405/531 (76.3%) |
| survival | wall | 470/554 (84.8%) | 460/539 (85.3%) | 446/530 (84.2%) |
| survival | rock | 483/624 (77.4%) | 463/610 (75.9%) | 472/600 (78.7%) |
| survival | heal | 246/594 (41.4%) | 237/578 (41.0%) | 231/572 (40.4%) |
| survival | purify | 184/565 (32.6%) | 186/542 (34.3%) | 179/544 (32.9%) |
| survival | mark | 97/535 (18.1%) | 95/518 (18.3%) | 88/519 (17.0%) |
| survival | bolt | 246/552 (44.6%) | 261/536 (48.7%) | 243/527 (46.1%) |
<!-- /AUTO:cmp_cards -->

<!-- AUTO:cmp_fusions -->
| 정책 | 융합 id | A 점유 (제출/전체) | A 기회 대비 (선택 턴/기회 턴) | F_roles 점유 (제출/전체) | F_roles 기회 대비 (선택 턴/기회 턴) | G_card_roles 점유 (제출/전체) | G_card_roles 기회 대비 (선택 턴/기회 턴) |
|---|---|---|---|---|---|---|---|
| simple | fire_wind | 43/255 (16.9%) | 41/299 (13.7%) | 44/258 (17.1%) | 42/302 (13.9%) | 46/269 (17.1%) | 44/308 (14.3%) |
| simple | wind_fire | 43/255 (16.9%) | 42/299 (14.0%) | 44/258 (17.1%) | 43/302 (14.2%) | 43/269 (16.0%) | 42/308 (13.6%) |
| simple | water_earth | 54/255 (21.2%) | 53/306 (17.3%) | 54/258 (20.9%) | 53/309 (17.2%) | 57/269 (21.2%) | 56/314 (17.8%) |
| simple | dark_fire | 28/255 (11.0%) | 28/284 (9.9%) | 28/258 (10.9%) | 28/287 (9.8%) | 29/269 (10.8%) | 29/296 (9.8%) |
| simple | fire_fire | 39/255 (15.3%) | 38/182 (20.9%) | 40/258 (15.5%) | 39/184 (21.2%) | 41/269 (15.2%) | 40/188 (21.3%) |
| simple | earth_light | 48/255 (18.8%) | 46/292 (15.8%) | 48/258 (18.6%) | 46/294 (15.6%) | 53/269 (19.7%) | 51/311 (16.4%) |
| greedy | fire_wind | 0/558 (0.0%) | 0/315 (0.0%) | 106/588 (18.0%) | 103/312 (33.0%) | 0/531 (0.0%) | 0/306 (0.0%) |
| greedy | wind_fire | 144/558 (25.8%) | 143/315 (45.4%) | 73/588 (12.4%) | 73/312 (23.4%) | 147/531 (27.7%) | 145/306 (47.4%) |
| greedy | water_earth | 52/558 (9.3%) | 51/319 (16.0%) | 57/588 (9.7%) | 56/322 (17.4%) | 32/531 (6.0%) | 32/316 (10.1%) |
| greedy | dark_fire | 133/558 (23.8%) | 133/297 (44.8%) | 127/588 (21.6%) | 127/294 (43.2%) | 130/531 (24.5%) | 130/290 (44.8%) |
| greedy | fire_fire | 143/558 (25.6%) | 140/192 (72.9%) | 137/588 (23.3%) | 134/190 (70.5%) | 141/531 (26.6%) | 138/188 (73.4%) |
| greedy | earth_light | 86/558 (15.4%) | 86/310 (27.7%) | 88/588 (15.0%) | 88/312 (28.2%) | 81/531 (15.3%) | 81/305 (26.6%) |
| survival | fire_wind | 0/695 (0.0%) | 0/485 (0.0%) | 161/765 (21.0%) | 157/472 (33.3%) | 0/668 (0.0%) | 0/465 (0.0%) |
| survival | wind_fire | 129/695 (18.6%) | 126/485 (26.0%) | 86/765 (11.2%) | 84/472 (17.8%) | 128/668 (19.2%) | 125/465 (26.9%) |
| survival | water_earth | 47/695 (6.8%) | 46/496 (9.3%) | 47/765 (6.1%) | 46/487 (9.4%) | 32/668 (4.8%) | 31/476 (6.5%) |
| survival | dark_fire | 92/695 (13.2%) | 92/447 (20.6%) | 84/765 (11.0%) | 84/439 (19.1%) | 92/668 (13.8%) | 92/432 (21.3%) |
| survival | fire_fire | 182/695 (26.2%) | 181/291 (62.2%) | 147/765 (19.2%) | 146/285 (51.2%) | 180/668 (26.9%) | 179/279 (64.2%) |
| survival | earth_light | 245/695 (35.3%) | 239/478 (50.0%) | 240/765 (31.4%) | 235/465 (50.5%) | 236/668 (35.3%) | 231/459 (50.3%) |
<!-- /AUTO:cmp_fusions -->

<!-- AUTO:cmp_rewards -->
제약: 자동 정책은 보상 화면에서 **항상 첫 번째 후보**를 고른다. 아래 값은 '제시 순서상 첫 자리에 온 비율'이며 선호를 뜻하지 않는다.

| 정책 | 유물 id | A 선택 (선택/제시) | F_roles 선택 (선택/제시) | G_card_roles 선택 (선택/제시) |
|---|---|---|---|---|
| simple | (보상 화면 수 / 제시 합 / 선택 합) | 96 / 269 / 96 | 96 / 269 / 96 | 104 / 291 / 104 |
| simple | abyss_mirror | 3/9 (33.3%) | 3/9 (33.3%) | 3/10 (30.0%) |
| simple | aether_crystal | 4/12 (33.3%) | 4/12 (33.3%) | 4/14 (28.6%) |
| simple | armillary | 3/9 (33.3%) | 3/9 (33.3%) | 3/9 (33.3%) |
| simple | coral_pendant | 4/10 (40.0%) | 4/10 (40.0%) | 4/10 (40.0%) |
| simple | ember_shard | 2/8 (25.0%) | 2/8 (25.0%) | 3/10 (30.0%) |
| simple | fate_compass | 2/4 (50.0%) | 2/4 (50.0%) | 2/4 (50.0%) |
| simple | fate_ring | 4/10 (40.0%) | 4/10 (40.0%) | 5/12 (41.7%) |
| simple | frozen_heart | 2/7 (28.6%) | 2/7 (28.6%) | 2/7 (28.6%) |
| simple | golden_scales | 5/13 (38.5%) | 5/13 (38.5%) | 5/14 (35.7%) |
| simple | guardian_crest | 2/8 (25.0%) | 2/8 (25.0%) | 4/10 (40.0%) |
| simple | hourglass | 4/6 (66.7%) | 4/6 (66.7%) | 5/7 (71.4%) |
| simple | ivory_dice | 5/11 (45.5%) | 5/11 (45.5%) | 5/11 (45.5%) |
| simple | jade_whistle | 4/11 (36.4%) | 4/11 (36.4%) | 4/12 (33.3%) |
| simple | lantern | 2/6 (33.3%) | 2/6 (33.3%) | 2/6 (33.3%) |
| simple | life_chalice | 4/13 (30.8%) | 4/13 (30.8%) | 5/14 (35.7%) |
| simple | linked_rings | 3/6 (50.0%) | 3/6 (50.0%) | 3/6 (50.0%) |
| simple | lucky_clover | 3/8 (37.5%) | 3/8 (37.5%) | 4/9 (44.4%) |
| simple | phoenix_heart | 5/10 (50.0%) | 5/10 (50.0%) | 5/12 (41.7%) |
| simple | ritual_dagger | 4/11 (36.4%) | 4/11 (36.4%) | 4/11 (36.4%) |
| simple | sealed_scroll | 2/8 (25.0%) | 2/8 (25.0%) | 2/10 (20.0%) |
| simple | shadow_cloak | 2/11 (18.2%) | 2/11 (18.2%) | 2/11 (18.2%) |
| simple | shadow_shard | 5/11 (45.5%) | 5/11 (45.5%) | 5/12 (41.7%) |
| simple | spellbook | 3/7 (42.9%) | 3/7 (42.9%) | 3/9 (33.3%) |
| simple | stone_seal | 4/14 (28.6%) | 4/14 (28.6%) | 4/15 (26.7%) |
| simple | storm_crown | 6/14 (42.9%) | 6/14 (42.9%) | 6/14 (42.9%) |
| simple | storm_feather | 3/16 (18.8%) | 3/16 (18.8%) | 3/16 (18.8%) |
| simple | sun_medallion | 6/13 (46.2%) | 6/13 (46.2%) | 7/14 (50.0%) |
| simple | thorn_wreath | 0/3 (0.0%) | 0/3 (0.0%) | 0/2 (0.0%) |
| greedy | (보상 화면 수 / 제시 합 / 선택 합) | 114 / 321 / 114 | 114 / 321 / 114 | 114 / 321 / 114 |
| greedy | abyss_mirror | 3/11 (27.3%) | 3/11 (27.3%) | 3/11 (27.3%) |
| greedy | aether_crystal | 4/14 (28.6%) | 4/14 (28.6%) | 4/14 (28.6%) |
| greedy | armillary | 4/10 (40.0%) | 4/10 (40.0%) | 4/10 (40.0%) |
| greedy | coral_pendant | 5/12 (41.7%) | 5/12 (41.7%) | 5/12 (41.7%) |
| greedy | ember_shard | 3/12 (25.0%) | 3/12 (25.0%) | 3/12 (25.0%) |
| greedy | fate_compass | 2/6 (33.3%) | 2/6 (33.3%) | 2/6 (33.3%) |
| greedy | fate_ring | 6/13 (46.2%) | 6/13 (46.2%) | 6/13 (46.2%) |
| greedy | frozen_heart | 2/9 (22.2%) | 2/9 (22.2%) | 2/9 (22.2%) |
| greedy | golden_scales | 5/15 (33.3%) | 5/15 (33.3%) | 5/15 (33.3%) |
| greedy | guardian_crest | 3/9 (33.3%) | 3/9 (33.3%) | 3/9 (33.3%) |
| greedy | hourglass | 5/8 (62.5%) | 5/8 (62.5%) | 5/8 (62.5%) |
| greedy | ivory_dice | 6/12 (50.0%) | 6/12 (50.0%) | 6/12 (50.0%) |
| greedy | jade_whistle | 4/15 (26.7%) | 4/15 (26.7%) | 4/15 (26.7%) |
| greedy | lantern | 2/6 (33.3%) | 2/6 (33.3%) | 2/6 (33.3%) |
| greedy | life_chalice | 5/15 (33.3%) | 5/15 (33.3%) | 5/15 (33.3%) |
| greedy | linked_rings | 4/7 (57.1%) | 4/7 (57.1%) | 4/7 (57.1%) |
| greedy | lucky_clover | 5/12 (41.7%) | 5/12 (41.7%) | 5/12 (41.7%) |
| greedy | phoenix_heart | 5/12 (41.7%) | 5/12 (41.7%) | 5/12 (41.7%) |
| greedy | ritual_dagger | 6/14 (42.9%) | 6/14 (42.9%) | 6/14 (42.9%) |
| greedy | sealed_scroll | 2/10 (20.0%) | 2/10 (20.0%) | 2/10 (20.0%) |
| greedy | shadow_cloak | 2/11 (18.2%) | 2/11 (18.2%) | 2/11 (18.2%) |
| greedy | shadow_shard | 5/13 (38.5%) | 5/13 (38.5%) | 5/13 (38.5%) |
| greedy | spellbook | 3/9 (33.3%) | 3/9 (33.3%) | 3/9 (33.3%) |
| greedy | stone_seal | 4/15 (26.7%) | 4/15 (26.7%) | 4/15 (26.7%) |
| greedy | storm_crown | 8/17 (47.1%) | 8/17 (47.1%) | 8/17 (47.1%) |
| greedy | storm_feather | 4/18 (22.2%) | 4/18 (22.2%) | 4/18 (22.2%) |
| greedy | sun_medallion | 7/14 (50.0%) | 7/14 (50.0%) | 7/14 (50.0%) |
| greedy | thorn_wreath | 0/2 (0.0%) | 0/2 (0.0%) | 0/2 (0.0%) |
| survival | (보상 화면 수 / 제시 합 / 선택 합) | 114 / 321 / 114 | 114 / 321 / 114 | 114 / 321 / 114 |
| survival | abyss_mirror | 3/11 (27.3%) | 3/11 (27.3%) | 3/11 (27.3%) |
| survival | aether_crystal | 4/14 (28.6%) | 4/14 (28.6%) | 4/14 (28.6%) |
| survival | armillary | 4/10 (40.0%) | 4/10 (40.0%) | 4/10 (40.0%) |
| survival | coral_pendant | 5/12 (41.7%) | 5/12 (41.7%) | 5/12 (41.7%) |
| survival | ember_shard | 3/12 (25.0%) | 3/12 (25.0%) | 3/12 (25.0%) |
| survival | fate_compass | 2/6 (33.3%) | 2/6 (33.3%) | 2/6 (33.3%) |
| survival | fate_ring | 6/13 (46.2%) | 6/13 (46.2%) | 6/13 (46.2%) |
| survival | frozen_heart | 2/9 (22.2%) | 2/9 (22.2%) | 2/9 (22.2%) |
| survival | golden_scales | 5/15 (33.3%) | 5/15 (33.3%) | 5/15 (33.3%) |
| survival | guardian_crest | 3/9 (33.3%) | 3/9 (33.3%) | 3/9 (33.3%) |
| survival | hourglass | 5/8 (62.5%) | 5/8 (62.5%) | 5/8 (62.5%) |
| survival | ivory_dice | 6/12 (50.0%) | 6/12 (50.0%) | 6/12 (50.0%) |
| survival | jade_whistle | 4/15 (26.7%) | 4/15 (26.7%) | 4/15 (26.7%) |
| survival | lantern | 2/6 (33.3%) | 2/6 (33.3%) | 2/6 (33.3%) |
| survival | life_chalice | 5/15 (33.3%) | 5/15 (33.3%) | 5/15 (33.3%) |
| survival | linked_rings | 4/7 (57.1%) | 4/7 (57.1%) | 4/7 (57.1%) |
| survival | lucky_clover | 5/12 (41.7%) | 5/12 (41.7%) | 5/12 (41.7%) |
| survival | phoenix_heart | 5/12 (41.7%) | 5/12 (41.7%) | 5/12 (41.7%) |
| survival | ritual_dagger | 6/14 (42.9%) | 6/14 (42.9%) | 6/14 (42.9%) |
| survival | sealed_scroll | 2/10 (20.0%) | 2/10 (20.0%) | 2/10 (20.0%) |
| survival | shadow_cloak | 2/11 (18.2%) | 2/11 (18.2%) | 2/11 (18.2%) |
| survival | shadow_shard | 5/13 (38.5%) | 5/13 (38.5%) | 5/13 (38.5%) |
| survival | spellbook | 3/9 (33.3%) | 3/9 (33.3%) | 3/9 (33.3%) |
| survival | stone_seal | 4/15 (26.7%) | 4/15 (26.7%) | 4/15 (26.7%) |
| survival | storm_crown | 8/17 (47.1%) | 8/17 (47.1%) | 8/17 (47.1%) |
| survival | storm_feather | 4/18 (22.2%) | 4/18 (22.2%) | 4/18 (22.2%) |
| survival | sun_medallion | 7/14 (50.0%) | 7/14 (50.0%) | 7/14 (50.0%) |
| survival | thorn_wreath | 0/2 (0.0%) | 0/2 (0.0%) | 0/2 (0.0%) |
<!-- /AUTO:cmp_rewards -->

<!-- AUTO:cmp_turn -->
상태·손패·실제 제출 계획은 전부 변형 A 의 턴 기록이다. '평가 규칙' 열만 바뀐다 (A = 현행, F_roles = `fusion_roles`, G_card_roles = `card_roles`).

| 정책 | 평가 규칙 | 비교 | 비교 수 | 대체 계획이 dominated | 대체 계획이 equal | 대체 계획이 tradeoff | 대체 계획이 dominates |
|---|---|---|---|---|---|---|---|
| simple | A | 뒤집기 fire_wind → wind_fire | 43 | 0 | 18 | 0 | 25 |
| simple | A | 뒤집기 wind_fire → fire_wind | 43 | 29 | 14 | 0 | 0 |
| simple | A | 미제출 `fire_wind` 넣기(턴별 최선) | 258 | 24 | 48 | 87 | 99 |
| simple | A | 미제출 `water_earth` 넣기(턴별 최선) | 253 | 22 | 44 | 113 | 74 |
| simple | A | `erosion` 대체(쌍) | 301 | 216 | 58 | 25 | 2 |
| simple | A | `erosion` 대체(기회별 최선) | 101 | 52 | 35 | 13 | 1 |
| simple | A | `erosion` 개별 사용 → 기본 방어 | 234 | 5 | 81 | 15 | 133 |
| simple | A | `mark` 대체(쌍) | 325 | 107 | 35 | 130 | 53 |
| simple | A | `mark` 대체(기회별 최선) | 109 | 8 | 23 | 40 | 38 |
| simple | A | `mark` 개별 사용 → 기본 방어 | 188 | 33 | 23 | 119 | 13 |
| simple | F_roles | 뒤집기 fire_wind → wind_fire | 43 | 4 | 15 | 16 | 8 |
| simple | F_roles | 뒤집기 wind_fire → fire_wind | 43 | 7 | 13 | 22 | 1 |
| simple | F_roles | 미제출 `fire_wind` 넣기(턴별 최선) | 258 | 4 | 42 | 49 | 163 |
| simple | F_roles | 미제출 `water_earth` 넣기(턴별 최선) | 253 | 22 | 44 | 114 | 73 |
| simple | F_roles | `erosion` 대체(쌍) | 301 | 216 | 58 | 25 | 2 |
| simple | F_roles | `erosion` 대체(기회별 최선) | 101 | 52 | 35 | 13 | 1 |
| simple | F_roles | `erosion` 개별 사용 → 기본 방어 | 234 | 5 | 81 | 15 | 133 |
| simple | F_roles | `mark` 대체(쌍) | 325 | 109 | 33 | 130 | 53 |
| simple | F_roles | `mark` 대체(기회별 최선) | 109 | 9 | 22 | 40 | 38 |
| simple | F_roles | `mark` 개별 사용 → 기본 방어 | 188 | 33 | 23 | 119 | 13 |
| simple | G_card_roles | 뒤집기 fire_wind → wind_fire | 43 | 0 | 20 | 0 | 23 |
| simple | G_card_roles | 뒤집기 wind_fire → fire_wind | 43 | 29 | 14 | 0 | 0 |
| simple | G_card_roles | 미제출 `fire_wind` 넣기(턴별 최선) | 258 | 25 | 50 | 83 | 100 |
| simple | G_card_roles | 미제출 `water_earth` 넣기(턴별 최선) | 253 | 31 | 47 | 109 | 66 |
| simple | G_card_roles | `erosion` 대체(쌍) | 301 | 136 | 76 | 62 | 27 |
| simple | G_card_roles | `erosion` 대체(기회별 최선) | 101 | 15 | 32 | 30 | 24 |
| simple | G_card_roles | `erosion` 개별 사용 → 기본 방어 | 234 | 48 | 41 | 132 | 13 |
| simple | G_card_roles | `mark` 대체(쌍) | 325 | 133 | 33 | 146 | 13 |
| simple | G_card_roles | `mark` 대체(기회별 최선) | 109 | 12 | 21 | 66 | 10 |
| simple | G_card_roles | `mark` 개별 사용 → 기본 방어 | 188 | 33 | 24 | 118 | 13 |
| greedy | A | 뒤집기 wind_fire → fire_wind | 144 | 112 | 32 | 0 | 0 |
| greedy | A | 미제출 `fire_wind` 넣기(턴별 최선) | 315 | 122 | 58 | 135 | 0 |
| greedy | A | 미제출 `water_earth` 넣기(턴별 최선) | 268 | 90 | 25 | 153 | 0 |
| greedy | A | `erosion` 대체(쌍) | 836 | 636 | 22 | 177 | 1 |
| greedy | A | `erosion` 대체(기회별 최선) | 302 | 193 | 19 | 89 | 1 |
| greedy | A | `erosion` 개별 사용 → 기본 방어 | 22 | 1 | 19 | 2 | 0 |
| greedy | A | `mark` 대체(쌍) | 635 | 357 | 42 | 235 | 1 |
| greedy | A | `mark` 대체(기회별 최선) | 216 | 63 | 28 | 124 | 1 |
| greedy | A | `mark` 개별 사용 → 기본 방어 | 55 | 8 | 18 | 29 | 0 |
| greedy | F_roles | 뒤집기 wind_fire → fire_wind | 144 | 55 | 29 | 60 | 0 |
| greedy | F_roles | 미제출 `fire_wind` 넣기(턴별 최선) | 315 | 54 | 52 | 201 | 8 |
| greedy | F_roles | 미제출 `water_earth` 넣기(턴별 최선) | 268 | 90 | 25 | 153 | 0 |
| greedy | F_roles | `erosion` 대체(쌍) | 836 | 636 | 22 | 177 | 1 |
| greedy | F_roles | `erosion` 대체(기회별 최선) | 302 | 193 | 19 | 89 | 1 |
| greedy | F_roles | `erosion` 개별 사용 → 기본 방어 | 22 | 1 | 19 | 2 | 0 |
| greedy | F_roles | `mark` 대체(쌍) | 635 | 357 | 42 | 235 | 1 |
| greedy | F_roles | `mark` 대체(기회별 최선) | 216 | 63 | 28 | 124 | 1 |
| greedy | F_roles | `mark` 개별 사용 → 기본 방어 | 55 | 8 | 18 | 29 | 0 |
| greedy | G_card_roles | 뒤집기 wind_fire → fire_wind | 144 | 112 | 32 | 0 | 0 |
| greedy | G_card_roles | 미제출 `fire_wind` 넣기(턴별 최선) | 315 | 122 | 58 | 134 | 1 |
| greedy | G_card_roles | 미제출 `water_earth` 넣기(턴별 최선) | 268 | 90 | 25 | 153 | 0 |
| greedy | G_card_roles | `erosion` 대체(쌍) | 836 | 469 | 78 | 249 | 40 |
| greedy | G_card_roles | `erosion` 대체(기회별 최선) | 302 | 97 | 51 | 120 | 34 |
| greedy | G_card_roles | `erosion` 개별 사용 → 기본 방어 | 22 | 3 | 18 | 1 | 0 |
| greedy | G_card_roles | `mark` 대체(쌍) | 635 | 357 | 42 | 235 | 1 |
| greedy | G_card_roles | `mark` 대체(기회별 최선) | 216 | 63 | 28 | 124 | 1 |
| greedy | G_card_roles | `mark` 개별 사용 → 기본 방어 | 55 | 8 | 18 | 29 | 0 |
| survival | A | 뒤집기 wind_fire → fire_wind | 129 | 96 | 33 | 0 | 0 |
| survival | A | 미제출 `fire_wind` 넣기(턴별 최선) | 485 | 113 | 46 | 320 | 6 |
| survival | A | 미제출 `water_earth` 넣기(턴별 최선) | 450 | 57 | 21 | 369 | 3 |
| survival | A | `erosion` 대체(쌍) | 1623 | 679 | 38 | 900 | 6 |
| survival | A | `erosion` 대체(기회별 최선) | 517 | 204 | 24 | 285 | 4 |
| survival | A | `erosion` 개별 사용 → 기본 방어 | 20 | 4 | 15 | 1 | 0 |
| survival | A | `mark` 대체(쌍) | 1325 | 243 | 31 | 1048 | 3 |
| survival | A | `mark` 대체(기회별 최선) | 413 | 48 | 19 | 343 | 3 |
| survival | A | `mark` 개별 사용 → 기본 방어 | 33 | 8 | 12 | 13 | 0 |
| survival | F_roles | 뒤집기 wind_fire → fire_wind | 129 | 77 | 27 | 24 | 1 |
| survival | F_roles | 미제출 `fire_wind` 넣기(턴별 최선) | 485 | 77 | 41 | 328 | 39 |
| survival | F_roles | 미제출 `water_earth` 넣기(턴별 최선) | 450 | 57 | 21 | 369 | 3 |
| survival | F_roles | `erosion` 대체(쌍) | 1623 | 679 | 38 | 900 | 6 |
| survival | F_roles | `erosion` 대체(기회별 최선) | 517 | 204 | 24 | 285 | 4 |
| survival | F_roles | `erosion` 개별 사용 → 기본 방어 | 20 | 4 | 15 | 1 | 0 |
| survival | F_roles | `mark` 대체(쌍) | 1325 | 243 | 31 | 1048 | 3 |
| survival | F_roles | `mark` 대체(기회별 최선) | 413 | 48 | 19 | 343 | 3 |
| survival | F_roles | `mark` 개별 사용 → 기본 방어 | 33 | 8 | 12 | 13 | 0 |
| survival | G_card_roles | 뒤집기 wind_fire → fire_wind | 129 | 96 | 33 | 0 | 0 |
| survival | G_card_roles | 미제출 `fire_wind` 넣기(턴별 최선) | 485 | 113 | 46 | 319 | 7 |
| survival | G_card_roles | 미제출 `water_earth` 넣기(턴별 최선) | 450 | 57 | 21 | 369 | 3 |
| survival | G_card_roles | `erosion` 대체(쌍) | 1623 | 368 | 72 | 1145 | 38 |
| survival | G_card_roles | `erosion` 대체(기회별 최선) | 517 | 47 | 47 | 391 | 32 |
| survival | G_card_roles | `erosion` 개별 사용 → 기본 방어 | 20 | 6 | 14 | 0 | 0 |
| survival | G_card_roles | `mark` 대체(쌍) | 1325 | 243 | 31 | 1048 | 3 |
| survival | G_card_roles | `mark` 대체(기회별 최선) | 413 | 48 | 19 | 343 | 3 |
| survival | G_card_roles | `mark` 개별 사용 → 기본 방어 | 33 | 8 | 12 | 13 | 0 |
<!-- /AUTO:cmp_turn -->

<!-- AUTO:turn_tool_checks -->
| 상태 출처 | 정책 | 평가 규칙 | 턴 | 평가한 쌍 | 불법이라 건너뜀 | 실제 계획 불법 | 기록 재현 일치 (실행 결과) | 평가로 원본 상태 변경 | copy() 범위 확인 |
|---|---|---|---|---|---|---|---|---|---|
| A | simple | A | 698 | 12642 | 0 | 0 | 698/698 | 0 | 예 |
| A | simple | F_roles | 698 | 12642 | 0 | 0 | 해당 없음 (규칙이 출처와 다름) | 0 | 예 |
| A | simple | G_card_roles | 698 | 12642 | 0 | 0 | 해당 없음 (규칙이 출처와 다름) | 0 | 예 |
| A | greedy | A | 760 | 11724 | 0 | 0 | 760/760 | 0 | 예 |
| A | greedy | F_roles | 760 | 11724 | 0 | 0 | 해당 없음 (규칙이 출처와 다름) | 0 | 예 |
| A | greedy | G_card_roles | 760 | 11724 | 0 | 0 | 해당 없음 (규칙이 출처와 다름) | 0 | 예 |
| A | survival | A | 1152 | 22356 | 0 | 0 | 1152/1152 | 0 | 예 |
| A | survival | F_roles | 1152 | 22356 | 0 | 0 | 해당 없음 (규칙이 출처와 다름) | 0 | 예 |
| A | survival | G_card_roles | 1152 | 22356 | 0 | 0 | 해당 없음 (규칙이 출처와 다름) | 0 | 예 |
<!-- /AUTO:turn_tool_checks -->
