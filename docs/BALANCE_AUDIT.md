# BALANCE_AUDIT — 카드 12종·순서 융합 6종 감사 (P0-03)

작성: 2026-12-09, 분기 `night/auto`. 대상: 현행 규칙(변형 A), 자동 정책 `simple`·`greedy`·`survival`, 시드 0~59.

> 이 문서의 수치는 전부 **자동 정책이 고른 계획**을 센 것이다. 사람의 선택, 재미, 채택 여부의 근거가 아니다.
> `<!-- AUTO:… -->` 구간의 표는 `automation/tools/audit_p0_03.py` 가 원자료에서 만든 것을 그대로 넣었고, `--check-doc` 으로 글자 단위 대조한다. 표 밖 본문의 수치는 그 표에서 옮겨 적은 것이다.

## 0. 요약

**관측 (변형 A, 실행해서 확인한 것)**

1. **`erosion`(침식) 저선택.** 선택/배분 기회가 greedy 52/373 (13.9%), survival 45/591 (7.6%). 개별 사용만 보면 greedy 22/373 (5.9%), survival 20/591 (3.4%). 고르지 않는 `simple` 은 264/373 (70.8%).
   고정 상태 비교에서, `simple` 이 침식을 개별 사용한 234회를 기본 방어(방어 10)로 바꾸면 기본 방어 쪽이 우세 133회, 완전히 같음 81회, 상충 15회, 침식 쪽 우세 5회였다. 적 고정 방어가 현재 노출 이하인 상태에서는 침식을 대신 넣은 계획이 거의 전부 열등했다(8.3절 조건별 표).
2. **`fire_wind`(화염 폭풍) 미선택.** 탐색 정책의 선택 턴/합법 기회 턴이 greedy 0/315, survival 0/485. 같은 두 장의 순서만 바꾼 `wind_fire`(집중 화염)는 greedy 143/315 (45.4%), survival 126/485 (26.0%). 제출된 `wind_fire` 를 `fire_wind` 로 뒤집은 계획은 greedy 144쌍 중 열등 112·같음 32·상충 0·우세 0, survival 129쌍 중 열등 96·같음 33·상충 0·우세 0.
3. **`mark`(암흑 표식)** 은 survival 에서만 저선택(97/535, 18.1%; greedy 143/371, 38.5%). 대체 비교는 상충이 가장 많아(greedy 기회별 최선 216건 중 상충 124, 열등 63) 일방적 열등 관계로 보지 않았다.
4. **`water_earth`(침식 붕괴)** 는 survival 에서 저선택(46/496, 9.3%; greedy 51/319, 16.0%). 미제출 턴에 넣어 본 결과도 상충 위주(greedy 268턴 중 상충 153, 열등 90).
5. **집중.** greedy 에서 `fireball`·`flare`·`blade`·`rock` 의 선택률이 85% 이상, survival 에서 `earth_light`(성역)의 제출 점유가 245/695 (35.3%).
6. **배분 제외는 0종.** `DEAL_EXCLUDED_EFFECTS = ["cleanse"]` 에 해당하는 카드가 현재 없고 `deal_pool` 은 12종 전부다. 위 저선택은 모두 "배분된 뒤 고르지 않은 것"이다.

**후보 2개 (둘 다 기본 꺼짐, 단독 변형으로 같은 시드 비교)**

| 후보 | 실험 키 | 변경 | 탐색 정책에서 본 변화 (A → 후보) |
|---|---|---|---|
| F_roles (기존 실험 재사용) | `fusion_roles` | `fire_wind`: 피해 46 → 44, 적의 다음 공격 -8(보스 -6) 추가 | `fire_wind` 선택 턴/기회: greedy 0/315 → 103/312 (33.0%), survival 0/485 → 157/472 (33.3%). 승률 greedy 55/60 → 57/60, survival 45/60 → 46/60 |
| G_card_roles (신규) | `card_roles` | `erosion`: 노출 6 → 노출 6 + 수 피해 12 | `erosion` 선택/기회: greedy 52/373 (13.9%) → 120/374 (32.1%), survival 45/591 (7.6%) → 87/560 (15.5%). 승률 greedy 55/60 → 55/60, survival 45/60 → 50/60 |

**확인하지 않은 것.** 승률 차이가 우연과 구분되는지(정책당 60시드, 통계 검정 안 함), 사람이 느끼는 선택의 재미, 실험을 켠 화면 표시(이번 작업은 화면을 띄우지 않았다), 프레임 시간. 어느 후보도 기본값으로 채택하지 않았다.

## 1. 원자료, 명령, 반올림

| 내용 | 경로 |
|---|---|
| 회차 원자료 (기존 필드 + `p0_02` 카운터 + `p0_03` 보상 제시·선택) | `captures/sim_p0_03/raw/<변형>__<정책>__0_60.jsonl` |
| 턴 기록 (손패, 제출 계획, 대조 계획 + `state`, `fuse_opp`, `exec`, `after`) | `captures/sim_p0_03/raw/<변형>__<정책>__0_60.turns.jsonl` |
| id 목록·실험 설정·`deal_pool`·카드/융합 수치 | `captures/sim_p0_03/raw/<변형>__<정책>__0_60.meta.json` |
| P0-02 지표(같은 정의)와 A 회귀 대조 | `captures/sim_p0_03/metrics.csv`, `metrics.json`, `baseline_check.json` |
| 감사 집계 (이 문서의 표) | `captures/sim_p0_03/audit.json`, `audit.csv`, `audit_tables.md` |
| 고정 상태 단일 턴 비교 집계·사례 로그 | `captures/sim_p0_03/turn_cmp/A__<정책>__rules_<규칙>.json`, `.examples.jsonl` |
| P0-02 원자료 재집계 대조 | `captures/sim_p0_03/p0_02_recheck/` |
| 실행 로그 | `captures/sim_p0_03/logs/` |
| 코드 | `tests/sim_exp.gd`(`--audit=1`), `tests/sim_audit_p0_03.gd`, `tests/audit_turn_p0_03.gd`, `automation/tools/audit_p0_03.py`, `tests/test_exp.gd`(e09, e10), `tests/test_p0_03.gd`(도구 검사) |

변형: `A`(실험 전부 꺼짐), `F_roles`(`fusion_roles` 만 켬), `G_card_roles`(`card_roles` 만 켬).

```bash
G="C:/tools/godot/Godot_v4.7.2-stable_win64_console.exe"
# 1) 선행 검증
python automation/tools/aggregate_sim_p0_02.py --self-test
"$G" --headless --path . --script res://tests/test_p0_02.gd
# 2) 시뮬 (변형 3 × 정책 3, 시드 0~59). <V> = A | F_roles | G_card_roles, <P> = simple | greedy | survival
"$G" --headless --path . --script res://tests/sim_exp.gd -- --variant=<V> --policy=<P> --from=0 --to=60 --out=captures/sim_p0_03/raw --metrics=1 --audit=1
# 3) P0-02 지표 + A 회귀 대조 (기준 captures/sim_v13 은 읽기만 한다)
python automation/tools/aggregate_sim_p0_02.py --input captures/sim_p0_03/raw --baseline captures/sim_v13 --out captures/sim_p0_03
# 4) 고정 상태 단일 턴 비교 (A 의 턴 상태를 규칙 3종으로 평가). <R> = A | F_roles | G_card_roles
"$G" --headless --path . --script res://tests/audit_turn_p0_03.gd -- --src=A --policy=<P> --rules=<R>
# 5) 감사 집계 → 표 재생성, 문서 대조
python automation/tools/audit_p0_03.py --self-test
"$G" --headless --path . --script res://tests/test_p0_03.gd
python automation/tools/audit_p0_03.py --check-doc      # 표를 문서에 다시 써넣을 때는 --write-doc
```

반올림: `audit.json`/`audit.csv` 의 `rate` 는 정수 분자÷분모를 소수 6자리로 반올림(Python `round`). 표의 백분율은 같은 정수에서 계산한 소수 첫째 자리(`'%.1f'`), 평균 전투 턴은 소수 둘째 자리(`'%.2f'`). 분모가 0 인 비율은 JSON `null`, CSV 빈칸, 표에서는 `해당 없음`.

## 2. 정의와 판정 임계값

P0-02 의 분자·분모(`tests/sim_metrics_p0_02.gd`, `aggregate_sim_p0_02.py`)를 그대로 쓰고, 빠져 있던 관측값만 `--audit=1` 로 추가했다. `--audit` 없이 `--metrics=1` 만 켠 출력은 P0-02 원자료와 같다(3절).

| 항목 | 분자 | 분모 |
|---|---|---|
| 카드 선택 | 제출 계획의 CARD 슬롯에 들어간 장수 (= 개별 사용 + 융합 재료) | 제출 직전 최종 손패에 그 id 가 나온 장수 = 배분 기회 |
| 카드 개별 사용 / 융합 재료 | 융합되지 않은 슬롯 / 융합된 두 슬롯에 들어간 장수 | 배분 기회 |
| 카드 실제 발동 | 실행 이벤트에 나온 장수 (개별 + 발동한 융합의 재료) | 선택 장수 |
| 융합 합법 기회 | — | 손패의 서로 다른 두 장을 슬롯 0·1 에 놓았을 때 `TurnPlan.can_fuse()` 가 참인 제출 턴 수 |
| 융합 선택 턴 | 제출 계획에 그 레시피가 1개 이상 있는 턴 수 | 합법 기회 턴 |
| 융합 제출 점유 | 그 레시피의 제출 횟수 | 그 변형×정책의 전체 제출 융합 횟수 (P0-02 `fusion_share`) |
| 융합 실제 발동 | 실행 이벤트의 융합 횟수 | 제출 횟수 |

제출한 행동이 전부 실행되지는 않는다. 적이 먼저 쓰러지거나 플레이어가 쓰러지면 남은 슬롯은 실행되지 않으므로 "선택"과 "실제 발동"을 따로 셌다.

판정 임계값(`audit_p0_03.py` 상수와 같다):

| 판정 | 조건 | 최소 기회 수 |
|---|---|---|
| 카드 저선택 | 선택/배분 기회 < 20% | 배분 기회 100장 이상 |
| 카드 집중 | 선택/배분 기회 ≥ 85% | 배분 기회 100장 이상 |
| 융합 저선택 | 선택 턴/합법 기회 턴 < 10% | 합법 기회 50턴 이상 |
| 융합 집중 | 제출 점유 ≥ 30% (6종 균등이면 16.7%) | 전체 제출 융합 100회 이상 |
| 표본 부족 | 최소 기회 수 미달 → 저선택·집중을 판정하지 않는다 | — |

`simple` 정책은 손패 앞의 4장을 그대로 내고 슬롯 0·2 에서 가능한 융합을 묶는다. 선택이 아니라 배분 위치의 결과이므로 `simple` 의 비율은 "고르지 않았을 때의 바탕값"으로만 읽고, 저선택·집중의 근거는 탐색 정책(`greedy`·`survival`)에서 찾는다.

## 3. 선행 검증과 입력 점검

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

이번 실행에서 확인한 것 (로그: `captures/sim_p0_03/logs/`):

- `python automation/tools/aggregate_sim_p0_02.py --self-test` → `SELF-TEST: 43 passed, 0 failed`, 종료 코드 0 (`p0_02_selftest.log`).
- `tests/test_p0_02.gd` → `RESULT: 171 passed, 0 failed`, 종료 코드 0 (`test_p0_02.log`).
- 커밋된 P0-02 원자료(`captures/sim_p0_02/raw`)를 다시 집계해 `captures/sim_p0_03/p0_02_recheck/` 에 썼다: `groups=15 rows=1725 checks_ok=True`, A 회귀 `ok=True`(180/180). 지표 행 1725개와 `baseline_check.json` 이 커밋된 `captures/sim_p0_02/` 의 것과 같았다. 기존 파일은 덮어쓰지 않았다.
- 이번 A 실행(`--audit=1`)과 v1.3 원기록(`captures/sim_v13`)의 대조는 위 표 아래 줄과 같다. "그 밖의 필드 차이 행 180"은 이번에 추가한 `p0_03` 필드 하나뿐이다(180행 모두 차이 필드 = `p0_03`). `outcome`·`turns` 와 나머지 기존 필드는 같다.
- `--audit` 를 뺀 `--metrics=1` 출력이 P0-02 원자료와 같은지는 시드 0~1(greedy)로 확인했다: 회차 행(`ms` 제외)과 턴 기록 25행이 `captures/sim_p0_02/raw` 의 같은 시드와 일치, `--audit=1` 턴 기록에서 추가 필드 4개를 빼면 같은 내용. 이 소형 확인의 출력 파일은 남기지 않았다.
- 9개 그룹 전부 검산 통과: 시드 집합 = 0~59, 중복 없음, 메타의 켜진 실험이 기대와 같음(A 전부 꺼짐, 후보는 자기 키만), 카드 12·기존 융합 6 id, 턴 기록 재집계 = P0-02 카운터, 선택 = 개별 + 재료, 제출한 융합은 전부 합법 기회 안, 실제 발동 ≤ 제출, 실제 발동 수 = 회차 행의 기존 `cards`/`fusions` 카운터, 계측으로 인한 상태 변경 0.

## 4. 배분 제외와 배분 후 미선택의 구분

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

- 효과가 `cleanse` 인 카드는 현재 데이터에 없다(`purify` 는 효과 `damage` + `cleanse` 표시). 따라서 **배분 제외 카드는 0종**이고, 메타의 `deal_pool` 은 카드 12종 전부다.
- 세 정책 모두 12종이 314장 이상 배분됐다. 5절의 "배분" 열이 전부 `배분됨` 인 이유다. 한 번도 배분되지 않은 카드(분모 0)는 이번 표본에 없다.
- 그러므로 7절의 저선택은 전부 **배분 후 미선택**이다.

## 5. 카드 12종 (변형 A, 정책별)

### 5.1 simple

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

### 5.2 greedy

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

### 5.3 survival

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

## 6. 순서 융합 6종 (변형 A, 정책별)

### 6.1 simple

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

### 6.2 greedy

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

### 6.3 survival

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

## 7. 저선택·집중 판정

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

- `simple` 의 `dark_fire` 저선택(28/284, 9.9%)은 선택의 결과가 아니다. `simple` 은 슬롯 0·2 에 우연히 암흑→화 순서로 놓인 경우에만 묶는다. 탐색 정책에서는 `dark_fire` 가 greedy 133/297 (44.8%), survival 92/447 (20.6%)로 저선택이 아니다.
- 탐색 정책 두 개에서 모두 저선택인 것은 카드 `erosion`, 융합 `fire_wind` 둘뿐이다. 후보는 이 둘에 연결했다(9절).
- "집중"은 기준을 넘은 항목을 적은 것이며, 이번에는 원인 재현과 후보를 만들지 않았다(9.3절).

## 8. 조건부 열등 관계 재현 (고정 상태 단일 턴)

### 8.1 방법

`tests/audit_turn_p0_03.gd` 가 변형 A 의 턴 기록마다 제출 직전 상태(`state` = `BattleState.to_dict()`)를 복원하고, **실제 제출 계획**과 **한 군데만 바꾼 대체 계획**을 비교한다.

- 같은 조건: 손패, 적(id·등급·HP·고정 방어·공격 보정·이번 턴 공격), 내 HP·방어, 노출·화상·저주, 유물·유물 사용 기록·강화, 턴 번호가 같은 하나의 상태에서 두 계획을 평가한다. 슬롯 예산은 규칙의 4칸.
- 합법 확인: 두 계획 모두 `Audit.plan_legal()`(슬롯 수 = 4, 손패 인덱스 범위·중복 없음, 융합은 `TurnPlan.fuse()`/`can_fuse()` 로 다시 묶어 확인)을 통과한 쌍만 평가한다.
- 평가: 계획마다 `state.copy()` 로 만든 **독립 복사본**에 `BattleEngine.resolve_turn()` 을 돌린다. 평가 전후 원본 상태의 `to_dict()` 문자열이 같은지 쌍마다 확인한다.
- `BattleState.copy()` 의 복사 범위: 스크립트 변수 21개가 전부 `to_dict()` 키에 있고, 배열·사전(`hand`, `relics`, `relic_used`, `upgrades`, `flags`)은 `duplicate()` 로 복사한다. 이 값들은 문자열 배열이거나 값이 bool·정수인 1단 사전이라 얕은 복사로 독립이다. 도구가 실행할 때마다 변수 목록 대조와 "복사본을 바꿔도 원본이 그대로인지"를 확인해 `copy_scope` 에 남긴다.
- 우열 판정(점수 없음): 결과 축 7개 — 승리 여부, 패배하지 않음, 적 HP 감소량, 턴 뒤 내 HP, 유효 노출, 화상, 저주 — 를 축별로 비교한다. 유효 노출 = min(노출, 적 고정 방어)(엔진이 `max(0, 방어 - 노출)` 만 쓰므로 방어를 넘는 노출은 효과가 없다). 유효 노출·화상·저주는 다음 턴으로 이어질 때만 의미가 있으므로, 두 계획 중 하나라도 그 턴에 전투를 끝냈으면 이 세 축은 비교하지 않는다. 턴 종료에 사라지는 남은 방어는 판정에 넣지 않고 로그에만 남긴다.
  - `dominated`: 대체 계획이 모든 축에서 같거나 나쁘고 한 축 이상 나쁨 / `dominates`: 그 반대 / `equal`: 전부 같음 / `tradeoff`: 좋아진 축과 나빠진 축이 함께 있음(상충).
- 비교 종류: `sub`(제출하지 않은 손패 카드 X 를 융합되지 않은 슬롯 1칸에 대신 넣기), `guard`(개별 사용한 카드의 슬롯을 기본 방어로), `unfuse`(융합을 풀어 같은 두 장을 개별 사용), `reverse`(융합의 두 슬롯 순서 뒤집기), `force`(합법이지만 제출하지 않은 융합을 슬롯 (i, i+1) 에 넣은 계획들 중 가장 나은 판정).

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

### 8.2 카드: 제출하지 않은 카드를 실제 계획에 대신 넣으면 (규칙 A)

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

### 8.3 저선택 카드 상세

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

### 8.4 융합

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

### 8.5 사례 로그 (원문은 `.examples.jsonl`)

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

### 8.6 읽은 결과

**`erosion`**

- 적용 조건이 갈린다. 적 고정 방어가 현재 노출 이하(`armor<=expose`)인 상태에서 침식을 대신 넣은 쌍: greedy `x_not_weak` 417쌍 중 열등 386·같음 8·상충 23·우세 0, `x_weak` 180쌍 중 열등 167·같음 7·상충 6·우세 0. survival 은 각각 411쌍 중 열등 374, 228쌍 중 열등 221.
- 적 고정 방어가 노출보다 큰(`armor>expose`) 상태에서는 우열이 뒤집히지는 않지만 상충이 주가 된다: greedy `x_not_weak` 221쌍 중 상충 133·열등 81·우세 1, survival 936쌍 중 상충 834·열등 80·우세 6. 고정 방어가 있는 적은 용암 골렘(방어 8)과 정예(방어 +3)다.
- 침식은 피해를 주지 않으므로 수 속성이 약점인 화염 포식자(`x_weak`)에서도 약점 배율의 이득이 없다.
- 기본 방어와의 관계: `simple` 이 침식을 개별 사용한 234회 중 기본 방어로 바꾼 계획이 우세 133·같음 81·상충 15·열등 5. 탐색 정책이 침식을 개별 사용한 경우(greedy 22회, survival 20회)는 대부분 바꿔도 결과가 같았다(같음 19, 15) — 남는 칸을 채운 것으로 읽힌다(추측).
- `mark` 와의 관계: 침식을 넣고 `mark` 를 뺀 쌍은 simple 27쌍 중 열등 21·같음 6, greedy 24쌍 중 열등 19·같음 5, survival 14쌍 중 열등 10·같음 4. 상충·우세는 0. 표식은 노출 8(침식 6 이상) + 저주를 준다.
- 상충하는 효과: 침식은 `water_earth` 의 재료(수 → 토)이기도 하다. 탐색 정책에서 침식 선택의 절반 이상이 재료다(greedy 재료 30 / 개별 22, survival 재료 25 / 개별 20).
- `armor<=expose` 에서도 상충이 조금 남는다(greedy 23 + 6쌍). 이 쌍들의 원인은 하나씩 확인하지 않았다.

**`fire_wind` 대 `wind_fire`**

- 두 레시피는 재료 원소·결과 원소(화)·효과(피해)가 같고 수치만 46 대 50 이다. 제출된 `wind_fire` 를 뒤집어 `fire_wind` 로 만든 계획은 세 정책 합쳐 316쌍(43 + 144 + 129) 중 우세·상충이 0이다. "같음"(14 + 32 + 33)은 피해 4 차이가 결과 축에 드러나지 않은 턴이다(예: 어느 쪽이든 처치).
- 반대 방향(`simple` 이 낸 `fire_wind` 43회를 `wind_fire` 로)은 우세 25·같음 18·열등 0.
- 우열이 뒤집히는 조건은 이번 A 표본에서 관측되지 않았다. 레시피를 조건으로 하는 유물이 있으면 달라질 수 있으나 표본에서는 나오지 않았다(관측 0건, 가능성 자체는 확인 안 함).
- 탐색 정책이 `fire_wind` 를 0회 낸 것은 이 관계와 맞는다. 다만 미제출 턴에 `fire_wind` 를 넣은 계획의 최선 판정은 상충도 많다(greedy 315턴 중 상충 135·열등 122·같음 58). 이는 "융합 자체를 넣는 것"의 득실이며, `wind_fire` 대비 열등과는 별개다.

**`mark`, `water_earth`**

- `mark`: 대체 쌍은 상충이 많다(survival 1325쌍 중 상충 1048, 열등 243). 저주(+4)와 노출 8이 다음 행동·다음 턴에 남기 때문이다. `armor<=expose` 에서는 열등 비중이 커진다(greedy 476쌍 중 열등 307, 상충 139).
- `water_earth`: 미제출 턴에 넣은 계획의 최선이 greedy 268턴 중 상충 153·열등 90·같음 25, survival 450턴 중 상충 369·열등 57. 일방적 열등으로 보지 않았다.

### 8.7 관측 한계

- **기준이 자동 정책의 계획이다.** 탐색 정책은 `AutoPlayer.best_plan()` 의 점수(피해 − 가중치×받은 피해 + 가중치×회복, 처치 +10000, 사망 −10000; greedy 1.3/0.8, survival 3.0/1.5)가 가장 큰 계획을 낸다. 이 점수에는 노출·화상·저주 같은 **다음 턴 이후의 가치가 없다.** 따라서 탐색 정책이 침식·표식을 덜 고르는 데에는 카드의 성능뿐 아니라 점수의 근시안이 섞여 있다. 이 문서의 우열 판정은 점수를 쓰지 않고 축별 비교만 했지만, 비교의 **기준 계획**은 여전히 그 점수가 고른 것이다.
- 탐색 정책의 실제 계획은 이미 점수 최대이므로 "대체 계획이 우세"는 거의 나올 수 없다(표에서 0~수 건). 우세 건수는 `simple` 에서만 의미가 있다. `simple` 은 손패 위치로 계획이 정해져 선택 편향이 가장 적다.
- **한 턴 결과만 본다.** 노출·화상·저주는 "수치가 크면 좋다"로만 비교했고, 그 뒤 몇 턴에 걸쳐 얼마나 이득인지는 평가하지 않았다. `tradeoff` 는 "어느 쪽이 낫다"가 아니라 "한 턴 결과만으로는 정할 수 없다"는 뜻이다.
- **대체 방법이 한 군데 교체다.** 카드 X 를 넣으면서 순서·융합을 함께 바꾸면 더 나은 계획이 있을 수 있다. 융합 `force` 만 여러 위치를 시도해 최선을 골랐다.
- 자동 정책은 재배분을 쓰지 않고, 보상은 항상 첫 후보를 고르며, 상점에서는 살 수 있는 것을 순서대로 산다. 유물·강화 구성이 사람 플레이와 다르다.
- 정책당 60시드다. 적·등급별로 나눈 칸은 표본이 수십 건 이하인 곳이 있다.

## 9. 개선 후보 (전부 기본 꺼짐, 채택 아님)

후보 수: **2개**(한도 2개). 탐색 정책 두 개에서 모두 저선택이고 고정 상태 비교로 원인이 재현된 것만 골랐다.

### 9.1 후보 1 — `fusion_roles` (기존 실험 재사용, 시뮬 변형 `F_roles`)

- 가설: `fire_wind` 가 0회인 원인은 같은 재료·같은 원소·같은 효과의 `wind_fire` 보다 수치만 낮기 때문이다. 수치 대신 **다른 역할**을 주면 순서 선택이 생긴다.
- 기존 `data/experiments.json` 의 `fusion_roles` 가 정확히 이 가설을 검증하므로 새 키를 만들지 않고 재사용했다.
- 변경 수치: `fire_wind` 피해 46 → 44, `attack_reduce` 8(보스 6) 추가 = 발동 뒤 이번 턴 적의 다음 공격 감소. `wind_fire`(50)는 그대로.
- 근거 로그: 6절(`fire_wind` 0/315, 0/485), 8.4절 뒤집기 표, `captures/sim_p0_03/turn_cmp/A__*__rules_A.json` 의 `reverse`.
- 구현: 이번에 규칙 코드는 바꾸지 않았다. `GameData.set_experiments()` 가 `_base_fusions` 를 복원한 뒤 패치하고 `fusion_by_pair` 를 다시 만든다. 공격 감소는 `BattleEngine.resolve_turn()` 안의 기존 `attack_reduce` 분기(미리보기·실행 공용)다. 복원 검사를 `tests/test_exp.gd` `e10_fusion_roles_restore` 로 추가했다.

### 9.2 후보 2 — `card_roles` (신규, 시뮬 변형 `G_card_roles`)

- 가설: `erosion` 저선택의 원인은 고정 방어가 없는(또는 이미 노출된) 적에게 개별 효과가 없다는 것이다. 노출은 유지하고 소량의 피해를 붙이면 "쓸 데 없는 턴"이 줄어든다.
- 변경 수치: `erosion` 효과 `expose`(값 6) → `expose_damage`(노출 6 먼저, 이어서 수 피해 12). `wave`(피해 18)보다 피해는 낮게 뒀다. 강화는 피해에 더해지고 노출은 6 그대로다.
- 근거 로그: 5절(`erosion` 13.9%, 7.6%), 8.3절 조건별 표와 기본 방어 비교, `captures/sim_p0_03/turn_cmp/A__*__rules_A.json` 의 `cards.erosion`.
- 구현:
  - `data/experiments.json`: `default.card_roles = false`, `card_roles.erosion = {effect: "expose_damage", value: 12, expose: 6}`.
  - `scripts/core/game_data.gd`: `exp.card_roles = false`. `load_all()` 이 `_base_cards` 를 보관하고, `set_experiments()` 는 **먼저 `cards` 를 기본으로 복원**한 뒤 켜진 경우에만 패치하고 `_index_cards()` 로 `card_by_id`·`deal_pool` 을 다시 만든다(융합·유물 복원과 같은 방식). `validate()` 는 `card_roles` 가 켜졌을 때만 카드의 `expose_damage` 를 허용한다.
  - `scripts/core/battle_engine.gd`: **변경 없음.** 융합용으로 이미 있던 `expose_damage` 분기를 카드도 그대로 탄다. 미리보기와 실행이 같은 `resolve_turn()` 이다.
  - UI·연출: 변경 없음. 실험을 켠 화면은 띄워 보지 않았다(확인 안 됨).
- 검사: `tests/test_exp.gd` `e09_card_roles` — 기본 꺼짐(JSON `default`, `GameData.exp` 로드 전·후), 켰을 때 효과(화염 포식자에 15 = 12×1.25 내림, 용암 골렘에 10 = 12 − (8 − 6), 표식 뒤 16, 강화 +3 → 15, `water_earth` 재료로는 그대로), 미리보기 = 실제, 반복 적용, 다른 실험으로 전환 시 꺼짐, `set_experiments({})` 뒤 카드 배열·id 인덱스·배분 풀·융합·유물·대표 전투 결과가 실험을 끈 새 `GameData` 인스턴스와 같음.

### 9.3 후보로 만들지 않은 것

- `mark`(survival 만 저선택), `water_earth`(survival 만 저선택): 고정 상태 비교가 상충 위주라 일방적 열등의 근거가 부족하다. `water_earth` 는 침식이 재료라 후보 2의 영향을 받는다(10.7절).
- 집중(greedy 의 화·풍·토 피해 카드 4종, survival 의 `earth_light`): 정책 점수 가중치의 결과일 수 있어(8.7절) 카드 문제로 단정하지 않았다. 원인 재현을 하지 않았으므로 후보도 없다.
- 후보 한도가 2개이고, 여러 후보를 묶으면 개별 효과를 가릴 수 없어 더 늘리지 않았다.

## 10. 현행 대 후보 비교 (같은 정책·같은 시드 0~59)

### 10.1 7층 회차 결과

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

### 10.2 카드별 선택률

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

### 10.3 융합 점유와 기회 대비 선택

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

### 10.4 보상 선택률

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

### 10.5 고정 상태 단일 턴 결과 (회차 결과와 별도)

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

### 10.6 프레임 시간

해당 없음. 이번 작업에서 같은 조건의 프레임 시간 측정 로그를 만들지 않았다(헤드리스 시뮬과 데이터 패치만 수행, 화면·연출 변경 없음). 과거 `captures/bench_*.txt` 는 이번 실행의 것이 아니므로 옮겨 적지 않는다.

### 10.7 읽은 결과

짝짓기: 후보마다 A 와 같은 정책·같은 시드(0~59)의 회차를 맞댔다. 같은 시드는 지도·경로 선택·보상 추첨이 같고, 전투 결과가 달라지면 그 뒤의 배분은 달라진다.

**F_roles (`fusion_roles`)**

- 회차: 승률 simple 1/60 → 1/60, greedy 55/60 → 57/60(패→승 2, 승→패 0), survival 45/60 → 46/60(패→승 2, 승→패 1). 평균 전투 턴 greedy 12.67 → 12.58, survival 19.20 → 18.65.
- 융합: `fire_wind` 선택 턴/기회 greedy 0/315 → 103/312 (33.0%), survival 0/485 → 157/472 (33.3%). `wind_fire` 는 greedy 143/315 (45.4%) → 73/312 (23.4%), survival 126/485 (26.0%) → 84/472 (17.8%). 융합 사용률 greedy 495/760 (65.1%) → 512/755 (67.8%), survival 594/1152 (51.6%) → 646/1119 (57.7%).
- 전략 변화율 greedy 614/760 (80.8%) → 627/755 (83.0%), survival 1054/1152 (91.5%) → 1010/1119 (90.3%). 빌드 다양성은 탐색 정책에서 59/60 그대로.
- 단일 턴(같은 A 상태): `wind_fire → fire_wind` 뒤집기가 greedy 144쌍에서 열등 112·같음 32·상충 0 → 열등 55·같음 29·상충 60, survival 129쌍에서 열등 96·같음 33 → 열등 77·같음 27·상충 24·우세 1. 일방적 열등이 일부 상충으로 바뀌었고, 열등으로 남은 쌍도 있다(그 쌍들의 조건은 하나씩 확인하지 않았다).

**G_card_roles (`card_roles`)**

- 회차: 승률 simple 1/60 → 3/60(패→승 2), greedy 55/60 → 55/60(패→승 1, 승→패 1), survival 45/60 → 50/60(패→승 5, 승→패 0). 평균 전투 턴 greedy 12.67 → 12.47, survival 19.20 → 18.43, simple 11.63 → 12.13.
- 카드: `erosion` 선택/기회 greedy 52/373 (13.9%) → 120/374 (32.1%), survival 45/591 (7.6%) → 87/560 (15.5%). survival 은 여전히 20% 미만이라 이 문서의 기준으로는 저선택이 풀리지 않았다. `simple` 은 264/373 (70.8%) → 265/379 (69.9%)(위치로 정해지므로 변화가 없는 것이 정상).
- 함께 움직인 것: `water_earth` 선택 턴/기회가 greedy 51/319 (16.0%) → 32/316 (10.1%), survival 46/496 (9.3%) → 31/476 (6.5%)로 줄었다. `wave` greedy 197/378 (52.1%) → 185/372 (49.7%), `mark` greedy 143/371 (38.5%) → 126/365 (34.5%). 침식을 개별로 쓰게 되면서 재료·대체 카드 사용이 줄었을 가능성이 있으나 원인은 확인하지 않았다(추측).
- 융합 사용률 greedy 495/760 (65.1%) → 470/748 (62.8%), survival 594/1152 (51.6%) → 574/1106 (51.9%). 전략 변화율 greedy 80.8% → 611/748 (81.7%), survival 91.5% → 1009/1106 (91.2%).
- 단일 턴(같은 A 상태): 침식 대체의 기회별 최선이 greedy 302건에서 열등 193·같음 19·상충 89·우세 1 → 열등 97·같음 51·상충 120·우세 34. `simple` 의 "침식 개별 사용 → 기본 방어" 234쌍은 기본 방어 우세 133·같음 81 → 우세 13·같음 41(기본 방어 열등 48, 상충 132).

**보상 선택률.** 자동 정책이 항상 첫 후보를 고르므로 10.4절의 값은 제시 순서의 결과다. 탐색 정책은 세 변형 모두 보상 화면 114회·제시 321·선택 114로 같았다. `simple` 의 G 만 화면 수가 늘었다(96 → 104): 전투를 더 이겨 보상 화면에 더 도달한 것이다.

**주의.** 정책당 60시드이고 통계 검정을 하지 않았다. 승률 2~5회차 차이가 우연과 구분되는지는 확인되지 않았다. 위 수치는 "후보가 자동 정책의 선택을 어느 방향으로 움직였는가"까지만 말해 준다.

## 11. 사람만 확인할 수 있는 것

- 현행과 두 후보를 같은 시드로 직접 플레이했을 때 매 턴 선택이 고민할 만한지. 특히 화+풍을 "피해 50" 과 "피해 44 + 적 공격 -8" 중 고르는 것이 재미있는 선택인지, 계산만 늘어나는지.
- 침식에 피해 12 가 붙었을 때 카드의 성격(준비 카드)이 흐려지는지, 표식과의 구분이 여전히 느껴지는지.
- 실험을 켠 전투 화면에서 카드·융합 문구("노출 6 후 피해 12", "피해 44 · 방해 8")가 읽기 좋은지. 이번 작업은 화면을 띄우지 않았다.
- 조합을 발견하는 성취감, 성장에 따른 전략 변화, 몰입감·조작감·타격감, 다시 하고 싶은지, 살 가치가 있는지. 자동 정책의 수치는 이 판단을 대신하지 않는다.
- 기본 채택 여부. 이 문서는 어느 후보도 채택하지 않았다.

**결정이 필요한 항목 (한 단어로 답할 수 있게)**

| 항목 | 선택지 |
|---|---|
| 후보 1 `fusion_roles` | ① 사람 플레이로 확인 후 결정(추천: 자동 수치는 방향만 보여 준다) ② 보류 ③ 수치 조정 후 재실험 ④ 다른 의견 |
| 후보 2 `card_roles` | ① 사람 플레이로 확인 후 결정(추천) ② 피해 수치 바꿔 재실험(survival 에서 여전히 20% 미만) ③ 보류 ④ 다른 의견 |
| 다음 감사 대상 | ① 정책 점수에 노출·저주의 다음 턴 가치를 넣어 `mark`·`water_earth` 다시 보기(추천: 8.7절의 가장 큰 한계) ② greedy 집중 카드 4종 원인 재현 ③ 지금은 없음 ④ 다른 의견 |

