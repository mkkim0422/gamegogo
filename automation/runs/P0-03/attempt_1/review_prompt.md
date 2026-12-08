너는 ELEMENTAL 프로젝트의 독립 검수자다. 구현 담당이 아래 지시서를 수행했다. 결과를 객관적으로 검수하라.
구현 담당의 말을 믿지 말고 현재 폴더의 실제 파일과 로그를 읽어 확인하라. 어떤 파일도 수정하지 마라.

[지시서]
# 지시서 P0-03

## 목표 (3줄 이내)

P0-02 원자료로 현행 카드 12종과 순서 융합 6종의 저선택, 선택 집중, 조건부 열등 관계를 감사하고 `docs/BALANCE_AUDIT.md`에 기록한다.  
관측 근거가 있는 개선 후보를 최대 2개 제안·구현하고, 각각 기본 꺼짐 상태로 등록해 현행과 같은 시드에서 비교한다.

## 구현 범위 (고칠 파일과 해야 할 일, 구체적으로)

- **`tests/sim_exp.gd`, `tests/sim_metrics_p0_02.gd`, `automation/tools/aggregate_sim_p0_02.py`** — P0-02의 A 변형, `simple`·`greedy`·`survival`, 시드 `0~59`를 기준으로 사용한다. 먼저 `test_p0_02.gd`, 집계기 자체 검사, A와 v1.3 원기록의 회귀 대조를 실행한다. 기존 P0-02 지표의 분자·분모와 계측 정의를 재사용한다. 새 후보는 `sim_exp.gd`에서 각각 단독 변형으로 실행하고 원자료와 집계를 `captures/sim_p0_03/`에 남긴다. 감사에 빠진 관측값만 계측 또는 집계에 추가하고, 계측을 끈 실행의 출력은 보존한다.
- **`docs/BALANCE_AUDIT.md`** — 메타 JSON의 ID를 기준으로 카드 12종과 기존 융합 6종을 정책별로 빠짐없이 나열한다. 카드에는 배분 기회와 선택 횟수를 적고, 개별 사용과 융합 재료 선택을 구분한다. `GameData.DEAL_EXCLUDED_EFFECTS`와 실제 `deal_pool`을 대조해 배분 제외와 배분 후 미선택을 구분한다. 융합에는 순서쌍, 합법 융합 기회, 제출 계획의 선택 횟수, 전체 융합 선택 중 점유율을 적는다. 합법 기회는 `TurnPlan.can_fuse()`를 기준으로 센다. 전투 종료로 제출한 행동이 실행되지 않을 수 있으므로, 실제 발동률을 제시할 때는 실행 결과를 별도로 센다. 저선택과 집중 판정의 임계값 및 최소 기회 수를 문서에 명시하고 정책별 분자·분모를 함께 공개한다. 분모가 0인 비율은 JSON `null`, CSV 빈칸, 보고서 `해당 없음`으로 표기한다.
- **조건부 열등 관계 재현** — 저선택 후보와 실제 대체 행동 또는 계획을 같은 턴 상태에서 비교한다. 같은 손패, 적, HP, 방어도, 유물·강화 및 슬롯 예산에서 두 계획이 합법인지 확인한 뒤 `BattleEngine.resolve_turn()`으로 평가한다. `BattleState.copy()`의 복사 범위를 확인하고 각 계획을 독립 상태에서 평가한다. 적 처치 여부, 양측 HP 변화, 남은 방어·상태 등 비교에 영향을 준 결과와 적용 조건을 로그에 남긴다. 우열이 뒤집히는 조건이나 상충하는 효과가 있으면 함께 적는다. `AutoPlayer.best_plan()`의 점수와 자동 정책의 선택 편향은 관측 한계로 기록한다.
- **`data/experiments.json`, `scripts/core/game_data.gd`, 필요 시 `scripts/core/battle_engine.gd`** — 감사에서 확인한 원인과 연결되는 후보만 구현한다. 기존 `fusion_roles`가 같은 가설을 검증하면 해당 변형을 재사용한다. 신규 후보는 `default`와 `GameData.exp` 양쪽에서 기본 `false`로 등록한다. `set_experiments()`가 기본 데이터를 복원한 다음 활성 패치를 적용하도록 하고, 카드 데이터를 바꾸는 경우에는 카드 배열과 ID 인덱스도 함께 복원한다. 융합을 바꾸는 경우에는 융합 배열과 순서쌍 인덱스를 함께 복원한다. 전투 로직이 필요한 후보는 미리보기와 실행이 공유하는 경로에 연결한다. 보고서에 실제 실험 키, 변경 수치, 근거 로그, 후보 수를 적고, 근거가 부족해 후보를 줄였으면 그 이유를 적는다.
- **`tests/test_exp.gd` 및 비교 산출물** — 신규 실험 키마다 기본 꺼짐, 켰을 때의 효과, 반복 적용, `set_experiments({})` 후 복원을 검사한다. 실험을 끈 새 `GameData` 인스턴스와 변경 대상 배열·인덱스 및 대표 전투 결과를 비교한다. 후보별로 A와 동일한 정책·시드의 7층 회차를 짝지어 승률, 전투 턴 수, 카드별 선택률, 융합 사용률, 전략 변화율, 빌드 다양성, 보상 선택률을 비교한다. 회차 결과와 고정 상태 단일 턴 결과는 별도 표로 적는다. 보상 선택률에는 자동 정책의 첫 후보 선택 제약을 표시한다. 프레임 시간은 동일 조건의 실행 측정 로그가 있을 때만 비교값을 기록한다. 보고서에는 모든 수치의 원자료 경로, 집계 명령, 반올림 규칙을 적는다.

## 하지 말 것

- 6장 배분·최대 4행동·인접 순서 융합과 기본 카드 12종·융합 6종·유물 30종을 유지한다. 마나, 개인 덱, 카드 제거, 신규 지역·콘텐츠, 카드 UI·연출 수정은 범위에서 제외한다.
- 실험을 기본값으로 채택하거나 여러 후보를 묶어 개별 효과를 판정하지 않는다. 기존 기준 로그를 덮어쓰거나 과거 v1.3 요약 수치를 이번 실행 결과로 옮기지 않는다.
- `main` 또는 `v13` 병합, 외부 배포, 결제, 새 유료 서비스, 세이브·인증 정보·원본 에셋 삭제, `C:\game` 및 다른 프로젝트 접근을 금지한다. 무인 작업에서는 영상과 대용량 파일을 생성하지 않는다.

## 합격 기준 (각 항목은 실행 명령 또는 파일 내용으로 기계적으로 확인 가능해야 한다. 최소 3개)

`criteria`의 `ok`는 첨부 검수 시점의 상태다. 아래 항목은 구현 산출물이나 이번 실행 로그가 첨부되지 않아 `null`로 기록한다. 실제 불일치가 확인되면 `false`로 기록한다.

| 기준 | 기계적 확인 방법 | ok |
|---|---|---|
| P0-02 선행 검증 | `python automation/tools/aggregate_sim_p0_02.py --self-test`와 `test_p0_02.gd`가 종료 코드 `0`을 반환하고, A 회귀 대조 `baseline_check.json`에 불일치가 없다. | `null` |
| 감사표의 완전성과 재현성 | `docs/BALANCE_AUDIT.md`에 기록한 집계 명령을 원자료로 다시 실행한다. A의 정책별 ID 집합이 메타 JSON의 카드 12종·기존 융합 6종과 일치하고, 감사표의 분자·분모·비율 및 열등 관계 사례 수치가 재생성 로그와 일치한다. | `null` |
| 동일 시드 비교 | A와 각 후보의 회차 JSONL에서 정책별 시드 집합이 각각 `0~59`이며 중복이 없다. 메타 JSON의 실험 설정에서 A는 전체 꺼짐, 후보 변형은 해당 후보만 켜짐을 확인한다. 회차 비교표와 단일 턴 비교표가 각각의 로그로 재현된다. | `null` |
| 실험 기본값과 복원 | `data/experiments.json`의 `default`와 `GameData.exp`에서 신규 실험 키가 모두 `false`이며 구현 후보는 최대 2개다. `test_exp.gd`의 효과·반복 적용·`set_experiments({})` 복원 검사가 통과한다. | `null` |
| 기존 테스트 4종 | 아래 네 스크립트가 각각 종료 코드 `0`을 반환하고 실행 로그에 실패, `SCRIPT ERROR`, `Parse Error`, `ERROR`가 없다. | `null` |

```powershell
$godot = 'C:/tools/godot/Godot_v4.7.2-stable_win64_console.exe'
foreach ($suite in 'test_runner', 'test_v1', 'test_exp', 'test_v13') {
    & $godot --headless --path . --script "res://tests/$suite.gd"
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
}
```

## 사람만 확인할 수 있는 것 (재미·몰입·조작감 — 합격 기준에 넣지 말고 따로 적는다)

- **`needs_human`** — 현행과 후보를 같은 시드에서 직접 플레이해 매 턴 선택이 고민할 만한지, 조합을 발견하는 성취감과 성장에 따른 전략 변화가 느껴지는지, 반복 계산이나 지루한 행동이 줄었는지 확인한다. 몰입감, 조작감, 타격감, 소리와 그림의 인상도 따로 기록한다.
- **`needs_human`** — 구매할 가치가 있는지, 한 판 뒤 다시 하고 싶은지, 경쟁작 대신 ELEMENTAL을 고를 이유가 있는지 확인한다. 자동 정책의 수치는 사람의 판단을 대신하지 않는다.
- **`needs_human`** — 첨부에는 이번 작업의 실행 화면·프레임 로그와 구현 산출물이 없다. 화면 및 자동 기준은 현재 `확인 안 됨`이며, Claude가 구현 후 실행 로그와 필요한 정지 화면으로 검증한다. 사람 플레이 평가와 기본 채택 결정은 사용자에게 남긴다.

[관리자가 직접 돌린 테스트 결과 (신뢰 가능)]
{"test_runner": {"ok": true, "passed": 1110, "failed": 0, "errors": 0, "exit": 0, "why": ""}, "test_v1": {"ok": true, "passed": 7063, "failed": 0, "errors": 0, "exit": 0, "why": ""}, "test_exp": {"ok": true, "passed": 2505, "failed": 0, "errors": 0, "exit": 0, "why": ""}, "test_v13": {"ok": true, "passed": 1020, "failed": 0, "errors": 0, "exit": 0, "why": ""}, "test_p0_01": {"ok": true, "passed": 143, "failed": 0, "errors": 0, "exit": 0, "why": ""}, "test_p0_02": {"ok": true, "passed": 171, "failed": 0, "errors": 0, "exit": 0, "why": ""}, "test_p0_03": {"ok": true, "passed": 32, "failed": 0, "errors": 0, "exit": 0, "why": ""}}

[변경 요약 (git diff --stat)]
698 +
 captures/sim_p0_03/raw/A__survival__0_60.jsonl     |    60 +
 captures/sim_p0_03/raw/A__survival__0_60.meta.json |   168 +
 .../sim_p0_03/raw/A__survival__0_60.turns.jsonl    |  1152 ++
 captures/sim_p0_03/raw/F_roles__greedy__0_60.jsonl |    60 +
 .../sim_p0_03/raw/F_roles__greedy__0_60.meta.json  |   168 +
 .../raw/F_roles__greedy__0_60.turns.jsonl          |   755 +
 captures/sim_p0_03/raw/F_roles__simple__0_60.jsonl |    60 +
 .../sim_p0_03/raw/F_roles__simple__0_60.meta.json  |   168 +
 .../raw/F_roles__simple__0_60.turns.jsonl          |   705 +
 .../sim_p0_03/raw/F_roles__survival__0_60.jsonl    |    60 +
 .../raw/F_roles__survival__0_60.meta.json          |   168 +
 .../raw/F_roles__survival__0_60.turns.jsonl        |  1119 ++
 .../sim_p0_03/raw/G_card_roles__greedy__0_60.jsonl |    60 +
 .../raw/G_card_roles__greedy__0_60.meta.json       |   169 +
 .../raw/G_card_roles__greedy__0_60.turns.jsonl     |   748 +
 .../sim_p0_03/raw/G_card_roles__simple__0_60.jsonl |    60 +
 .../raw/G_card_roles__simple__0_60.meta.json       |   169 +
 .../raw/G_card_roles__simple__0_60.turns.jsonl     |   728 +
 .../raw/G_card_roles__survival__0_60.jsonl         |    60 +
 .../raw/G_card_roles__survival__0_60.meta.json     |   169 +
 .../raw/G_card_roles__survival__0_60.turns.jsonl   |  1106 ++
 .../turn_cmp/A__greedy__rules_A.examples.jsonl     |   693 +
 .../sim_p0_03/turn_cmp/A__greedy__rules_A.json     |  2528 +++
 .../A__greedy__rules_F_roles.examples.jsonl        |   697 +
 .../turn_cmp/A__greedy__rules_F_roles.json         |  2528 +++
 .../A__greedy__rules_G_card_roles.examples.jsonl   |   719 +
 .../turn_cmp/A__greedy__rules_G_card_roles.json    |  2528 +++
 .../turn_cmp/A__simple__rules_A.examples.jsonl     |  1022 +
 .../sim_p0_03/turn_cmp/A__simple__rules_A.json     |  2510 +++
 .../A__simple__rules_F_roles.examples.jsonl        |  1029 +
 .../turn_cmp/A__simple__rules_F_roles.json         |  2510 +++
 .../A__simple__rules_G_card_roles.examples.jsonl   |  1034 +
 .../turn_cmp/A__simple__rules_G_card_roles.json    |  2510 +++
 .../turn_cmp/A__survival__rules_A.examples.jsonl   |   767 +
 .../sim_p0_03/turn_cmp/A__survival__rules_A.json   |  2558 +++
 .../A__survival__rules_F_roles.examples.jsonl      |   770 +
 .../turn_cmp/A__survival__rules_F_roles.json       |  2558 +++
 .../A__survival__rules_G_card_roles.examples.jsonl |   782 +
 .../turn_cmp/A__survival__rules_G_card_roles.json  |  2558 +++
 data/experiments.json                              |    11 +-
 docs/BALANCE_AUDIT.md                              |  1035 +
 scripts/core/game_data.gd                          |    39 +-
 tests/audit_turn_p0_03.gd                          |   352 +
 tests/sim_audit_p0_03.gd                           |   168 +
 tests/sim_exp.gd                                   |    55 +-
 tests/test_exp.gd                                  |   184 +-
 tests/test_p0_03.gd                                |   123 +
 94 files changed, 94278 insertions(+), 14 deletions(-)

[읽을 자료]
- 전체 변경: C:\민규앱\123\elemental_godot\automation\runs\P0-03\attempt_1\diff.patch
- 구현 담당 보고: C:\민규앱\123\elemental_godot\automation\runs\P0-03\attempt_1\RESULT.json
- 테스트 로그: C:\민규앱\123\elemental_godot\automation\runs\P0-03\attempt_1 폴더의 test_*.txt

[판정 규칙]
- 지시서의 합격 기준을 항목별로 확인한다. 하나라도 확인되지 않으면 fail.
- 기본 규칙 데이터 기본값 변경, 기존 검사 삭제·약화, worktree 밖 변경 흔적, 지어낸 수치가 있으면 fail.
- 원화 부족 등 코드로 해결할 수 없는 이유로 진행이 불가능하면 hold.
- 재미·몰입·조작감은 판정하지 말고 needs_human 에 적는다. 자동 테스트 통과를 재미의 근거로 쓰지 않는다.
- pass 는 네가 직접 읽어 확인한 근거(파일 경로·줄·수치)를 evidence 에 2개 이상 적을 때만 가능하다.

마지막에 아래 JSON 하나만 출력하라 (다른 JSON 금지):
{"verdict": "pass|fail|hold", "criteria": [{"item": "합격 기준", "ok": true, "evidence": "확인한 파일·수치"}], "evidence": ["..."], "fixes": ["불합격 시 구체적 수정 지시"], "needs_human": ["..."]}
