너는 ELEMENTAL 프로젝트의 독립 검수자다. 구현 담당이 아래 지시서를 수행했다. 결과를 객관적으로 검수하라.
구현 담당의 말을 믿지 말고 현재 폴더의 실제 파일과 로그를 읽어 확인하라. 어떤 파일도 수정하지 마라.

[지시서]
# 지시서 P0-02

## 목표 (3줄 이내)

기존 시드 0~59와 3개 자동 정책을 유지하고, 변형·정책별 기본 카드 12종 사용률, 기존 융합 6종 선택률, 같은 손패에서 적에 따른 전략 변화율, 종료 시점 유물 조합 다양성을 CSV와 JSON으로 산출한다.  
현행 A의 시드·정책별 승패와 전투 턴 수를 `captures/sim_v13`의 원기록과 대조해 계측 전후의 동일성을 검증한다.

## 구현 범위 (고칠 파일과 해야 할 일, 구체적으로)

- **`tests/sim_exp.gd`**  
  기존 `VARIANTS`, `_plan_for(s, policy)`, `_run(seed_in, policy)` 흐름과 기존 출력 필드를 유지한다. 지표 수집은 명시적으로 켤 수 있게 하고, 원자료는 `captures/sim_p0_02/`에 쓴다. 턴마다 실제로 제출한 최종 손패와 계획을 `execute()` 전에 읽는다. 재배분이 있었다면 재배분 후 손패만 집계한다. 회차 종료 시 기존 `relic_ids`를 사용하고, 변형·정책·시드별로 집계에 필요한 정수 카운터와 종료 결과를 남긴다.
  - **카드 사용률**은 해당 카드 ID가 제출 계획에 들어간 장수 ÷ 해당 ID가 최종 손패에 나온 장수다. `TurnPlan.slots`의 `CARD` 슬롯에서 `hand` 인덱스를 실제 카드 ID로 변환한다. 같은 ID 두 장은 각각 세고, 융합 재료 두 장도 각각 센다. 기본 방어와 빈 슬롯은 제외한다. 턴 중 전투가 끝나 발동하지 못한 카드도 제출 계획에는 포함한다. ID 목록은 `GameData.cards`에서 가져와 배분되지 않은 카드도 출력한다.
  - **융합 선택률**은 해당 레시피의 제출 횟수 ÷ 전체 제출 융합 횟수다. `TurnPlan.fusions`의 시작 슬롯마다 `fusion_recipe(i, data, hand)`로 레시피 ID를 확인해 한 번씩 센다. 기본 실험 설정으로 로드한 `GameData.fusions`에서 기존 6종의 ID를 확보한다. 실험 레시피는 별도 행으로 출력하고 전체 융합 분모에 포함한다. 레시피가 선택되지 않은 턴의 비중을 알 수 있게 융합이 있는 턴 수와 전체 제출 턴 수도 기록한다.
  - **전략 변화율**은 같은 턴 상태에서 현재 적과 대조 적의 정책 선택 계획이 달라진 비교 수 ÷ 유효 비교 수다. 실제 제출 직전 `BattleState.copy()`로 독립 상태를 만들고, `GameData.enemies`에서 현재 적과 ID가 다른 대조 적 하나를 ID 정렬과 고정 순환 규칙으로 고른다. 양쪽에 같은 손패 순서, 플레이어 HP·방어, 턴, 유물·강화 및 정책 설정을 유지한다. 대조 쪽에는 적 ID·원소·HP/최대 HP·방어·등급·공격 보정을 기존 적 초기화 규칙에 맞게 구성하고, 적별 상태와 실험 플래그의 초기화 방식을 문서화한다. 양쪽 최선 계획은 해당 정책이 사용하는 탐색 경로와 동일한 점수·동점 처리로 구한다. 탐색을 사용하지 않는 정책은 `null`과 사유를 기록한다. 계획 비교에는 슬롯 순서, 카드 ID, 기본 방어·빈 슬롯, 융합 시작 위치와 레시피 ID를 사용한다. 동일 카드끼리 손패 인덱스만 바뀐 경우는 동일 계획이다. 대조 적 선택과 평가에 실제 회차·전투 RNG를 사용하거나 실제 상태를 변경하지 않는다. 평가가 불가능한 비교는 사유별로 세어 보고한다.
- **`automation/tools/aggregate_sim_p0_02.py`**  
  Python 표준 라이브러리만 사용한다. `--input`, `--baseline`, `--out`을 받고, `metrics.csv`, `metrics.json`, `baseline_check.json`을 생성한다. 변형×정책별로 정수 분자와 분모를 합산한 뒤 비율을 계산한다. 비율은 0~1로 기록하고, 분모가 0이면 JSON은 `null`, CSV는 빈칸으로 쓴다. 두 지표 파일에는 같은 집계값을 넣고 출력 순서를 고정한다.
  - **유물 조합 다양성**은 회차 종료 시 `relic_ids`를 정렬한 조합을 기준으로 집계한다. 획득 순서는 무시하고, 빈 조합도 집계한다. 조합별 회차 수, 고유 조합 수, 비교 가능한 종료 회차 수, 고유 조합 수 ÷ 비교 가능한 종료 회차 수를 출력한다. 승패별 종료 표본 수도 남기고, 타임아웃 등 미완료 회차는 따로 센다. 변형 간 게임 결과 차이를 해석할 수 있게 동일 시드의 승률과 기존 정의에 따른 전투 턴 수도 함께 출력한다. 기존 원자료에 보상 선택 정보가 있으면 해당 집계를 보존한다.
  - **A 회귀 비교**는 `captures/sim_v13/`의 기존 JSONL을 실제 스키마에 맞춰 읽고, 변형 A의 `(정책, 시드)`를 키로 승패와 턴 수를 행 단위에서 정확히 비교한다. 중복·누락·차이를 별도로 기록한다. 실제 불일치는 종료 코드 1로 보고하고, 필수 원기록이 없거나 필드를 확인할 수 없으면 `ok: null`과 사유를 남긴다. 과거 요약 승률이나 새로 재실행한 값을 원기록 대신 쓰지 않는다.
- **`docs/DEV_REPORT.md`**  
  P0-02 항목에 실제 실행 명령, 산출물 경로, 지표별 분자·분모·표본 단위, 대조 적 선택과 상태 초기화 규칙, 미완료 회차 및 0분모 처리를 적는다. 전략 변화율은 단일 턴 대조 실험으로, 승률·턴 수·유물 조합은 전체 회차 결과로 적는다. 기존 자동 정책이 보상 첫 후보를 고르는 한계를 명시한다. 기존 시뮬 CLI와 JSONL의 정확한 필드명은 구현 시작 시 소스와 원자료에서 확인해 재현 명령에 반영한다.

## 하지 말 것

- `scripts/core/`, 플레이 UI·에셋, `data/experiments.json`을 수정하거나 실험을 기본값으로 채택하지 않는다. 카드·융합·유물 구성, 기존 정책, 시드, 보상 선택, 실행 종료 조건과 턴 계산을 유지한다.
- `captures/sim_v13/`을 덮어쓰거나 원기록을 재생성하지 않는다. `main`·`v13` 병합, 외부 배포, 결제, 유료 서비스 추가, 중요 데이터 삭제, `C:\game` 및 다른 프로젝트 접근을 금지한다. 무인 작업 중 영상이나 대용량 파일을 만들지 않는다.
- 자동 정책 지표를 사람의 선택이나 재미 검증 결과로 보고하지 않는다.

## 합격 기준 (각 항목은 실행 명령 또는 파일 내용으로 기계적으로 확인 가능해야 한다. 최소 3개)

판정 필드 `ok`는 실행 증거로 충족을 확인하면 `true`, 실제 불일치나 오류를 확인하면 `false`, 자료나 실행 증거가 없어 확인할 수 없으면 `null`로 기록한다.

| 검사 | 확인 방법 | 현재 `ok` |
|---|---|---|
| A 회귀 일치 | `python automation/tools/aggregate_sim_p0_02.py --input captures/sim_p0_02/raw --baseline captures/sim_v13 --out captures/sim_p0_02` 실행 후 `baseline_check.json`에서 시드 0~59 × 3정책의 180개 키, 승패·턴 수 일치 180개, 누락·중복·불일치 0개를 확인한다. | `null` |
| 지표 산출물과 계산 검증 | `metrics.csv`와 `metrics.json`에서 모든 실행 변형×정책의 기본 카드 12행, 기존 융합 6행, 전략 변화율 및 유물 조합 집계를 확인한다. CSV와 JSON의 수치가 일치하고, 유효한 모든 비율을 정수 분자·분모로 재계산할 수 있어야 한다. 카드 선택 건수는 손패 출현 건수 이하, 전체 레시피별 선택 건수의 합은 전체 융합 건수, 전략 변경 건수는 유효 비교 건수 이하, 조합별 회차 수의 합은 비교 가능한 종료 회차 수와 같아야 한다. | `null` |
| 경계 사례 검증 | 집계 스크립트의 `--self-test`에서 중복 카드·융합 재료, 미선택 기본 ID의 0건 행, 0분모, 동일 ID 카드의 인덱스 교환, 융합만 달라진 계획, 획득 순서가 다른 동일 유물 조합, A 승패 또는 턴 수 불일치 검출을 검증한다. GDScript에서 산출하는 값은 실제 시뮬 계측 경로의 소형 입력으로 확인하고, 실행 명령과 기대값을 보고서에 남긴다. | `null` |
| 기존 테스트 4종 | 프로젝트 루트에서 `godot --headless --path . --script res://tests/<파일>`로 `test_runner.gd`, `test_v1.gd`, `test_exp.gd`, `test_v13.gd`를 각각 실행한다. 네 실행 모두 종료 코드 0, 실패 검사 0개, 스크립트·파싱·실행 오류 0개를 확인한다. | `null` |
| 재현 문서 | `docs/DEV_REPORT.md`에 시드 0~59 전체 시뮬 실행 명령, 집계·검증 명령, 기준 및 결과 파일 경로, 네 지표의 계산 정의가 있는지 확인한다. | `null` |

## 사람만 확인할 수 있는 것 (재미·몰입·조작감 — 합격 기준에 넣지 말고 따로 적는다)

- `needs_human` — 구매할 가치가 있는지, 한 판 뒤 다시 하고 싶은지, 매 턴 고민이 재미있는지, 성장에 따라 플레이 방식이 달라지는지, 조합 발견에 성취감이 있는지, 경쟁작 대신 고를 이유가 있는지, 지루하거나 불필요한 요소가 있는지는 사람 확인 필요. 몰입감·조작감·타격감·소리·그림의 인상도 실제 플레이로 확인한다.
- `needs_human` — 첨부에 원본 JSONL, 신규 산출물, 이번 작업의 실행 로그나 화면 증거가 없어 합격 기준은 `null`이다. 구현 담당이 원기록과 실행 결과를 확보해 기계 검증을 완료한다. 화면 품질은 이번 작업 범위 밖이다.

[관리자가 직접 돌린 테스트 결과 (신뢰 가능)]
{"test_runner": {"ok": true, "passed": 1110, "failed": 0, "errors": 0, "exit": 0, "why": ""}, "test_v1": {"ok": true, "passed": 7063, "failed": 0, "errors": 0, "exit": 0, "why": ""}, "test_exp": {"ok": true, "passed": 2386, "failed": 0, "errors": 0, "exit": 0, "why": ""}, "test_v13": {"ok": true, "passed": 1020, "failed": 0, "errors": 0, "exit": 0, "why": ""}, "test_p0_01": {"ok": true, "passed": 143, "failed": 0, "errors": 0, "exit": 0, "why": ""}, "test_p0_02": {"ok": true, "passed": 171, "failed": 0, "errors": 0, "exit": 0, "why": ""}}

[변경 요약 (git diff --stat)]
60.meta.json   |    43 +
 captures/sim_p0_02/raw/A__greedy__0_60.turns.jsonl |   760 +
 captures/sim_p0_02/raw/A__simple__0_60.jsonl       |    60 +
 captures/sim_p0_02/raw/A__simple__0_60.meta.json   |    43 +
 captures/sim_p0_02/raw/A__simple__0_60.turns.jsonl |   698 +
 captures/sim_p0_02/raw/A__survival__0_60.jsonl     |    60 +
 captures/sim_p0_02/raw/A__survival__0_60.meta.json |    43 +
 .../sim_p0_02/raw/A__survival__0_60.turns.jsonl    |  1152 ++
 .../sim_p0_02/raw/D_combined__greedy__0_60.jsonl   |    60 +
 .../raw/D_combined__greedy__0_60.meta.json         |    43 +
 .../raw/D_combined__greedy__0_60.turns.jsonl       |   758 +
 .../sim_p0_02/raw/D_combined__simple__0_60.jsonl   |    60 +
 .../raw/D_combined__simple__0_60.meta.json         |    43 +
 .../raw/D_combined__simple__0_60.turns.jsonl       |   722 +
 .../sim_p0_02/raw/D_combined__survival__0_60.jsonl |    60 +
 .../raw/D_combined__survival__0_60.meta.json       |    43 +
 .../raw/D_combined__survival__0_60.turns.jsonl     |  1115 ++
 .../sim_p0_02/raw/D_relics__greedy__0_60.jsonl     |    60 +
 .../sim_p0_02/raw/D_relics__greedy__0_60.meta.json |    43 +
 .../raw/D_relics__greedy__0_60.turns.jsonl         |   763 +
 .../sim_p0_02/raw/D_relics__simple__0_60.jsonl     |    60 +
 .../sim_p0_02/raw/D_relics__simple__0_60.meta.json |    43 +
 .../raw/D_relics__simple__0_60.turns.jsonl         |   712 +
 .../sim_p0_02/raw/D_relics__survival__0_60.jsonl   |    60 +
 .../raw/D_relics__survival__0_60.meta.json         |    43 +
 .../raw/D_relics__survival__0_60.turns.jsonl       |  1167 ++
 .../sim_p0_02/raw/D_rewards__greedy__0_60.jsonl    |    60 +
 .../raw/D_rewards__greedy__0_60.meta.json          |    43 +
 .../raw/D_rewards__greedy__0_60.turns.jsonl        |   761 +
 .../sim_p0_02/raw/D_rewards__simple__0_60.jsonl    |    60 +
 .../raw/D_rewards__simple__0_60.meta.json          |    43 +
 .../raw/D_rewards__simple__0_60.turns.jsonl        |   701 +
 .../sim_p0_02/raw/D_rewards__survival__0_60.jsonl  |    60 +
 .../raw/D_rewards__survival__0_60.meta.json        |    43 +
 .../raw/D_rewards__survival__0_60.turns.jsonl      |  1157 ++
 captures/sim_p0_02/raw/F_roles__greedy__0_60.jsonl |    60 +
 .../sim_p0_02/raw/F_roles__greedy__0_60.meta.json  |    43 +
 .../raw/F_roles__greedy__0_60.turns.jsonl          |   755 +
 captures/sim_p0_02/raw/F_roles__simple__0_60.jsonl |    60 +
 .../sim_p0_02/raw/F_roles__simple__0_60.meta.json  |    43 +
 .../raw/F_roles__simple__0_60.turns.jsonl          |   705 +
 .../sim_p0_02/raw/F_roles__survival__0_60.jsonl    |    60 +
 .../raw/F_roles__survival__0_60.meta.json          |    43 +
 .../raw/F_roles__survival__0_60.turns.jsonl        |  1119 ++
 docs/DEV_REPORT.md                                 |   120 +
 tests/sim_exp.gd                                   |    58 +-
 tests/sim_metrics_p0_02.gd                         |   194 +
 tests/test_p0_02.gd                                |   157 +
 74 files changed, 37382 insertions(+), 11 deletions(-)

[읽을 자료]
- 전체 변경: C:\민규앱\123\elemental_godot\automation\runs\P0-02\attempt_1\diff.patch
- 구현 담당 보고: C:\민규앱\123\elemental_godot\automation\runs\P0-02\attempt_1\RESULT.json
- 테스트 로그: C:\민규앱\123\elemental_godot\automation\runs\P0-02\attempt_1 폴더의 test_*.txt

[판정 규칙]
- 지시서의 합격 기준을 항목별로 확인한다. 하나라도 확인되지 않으면 fail.
- 기본 규칙 데이터 기본값 변경, 기존 검사 삭제·약화, worktree 밖 변경 흔적, 지어낸 수치가 있으면 fail.
- 원화 부족 등 코드로 해결할 수 없는 이유로 진행이 불가능하면 hold.
- 재미·몰입·조작감은 판정하지 말고 needs_human 에 적는다. 자동 테스트 통과를 재미의 근거로 쓰지 않는다.
- pass 는 네가 직접 읽어 확인한 근거(파일 경로·줄·수치)를 evidence 에 2개 이상 적을 때만 가능하다.

마지막에 아래 JSON 하나만 출력하라 (다른 JSON 금지):
{"verdict": "pass|fail|hold", "criteria": [{"item": "합격 기준", "ok": true, "evidence": "확인한 파일·수치"}], "evidence": ["..."], "fixes": ["불합격 시 구체적 수정 지시"], "needs_human": ["..."]}
