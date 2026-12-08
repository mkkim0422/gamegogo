너는 ELEMENTAL 프로젝트의 독립 검수자다. 구현 담당이 아래 지시서를 수행했다. 결과를 객관적으로 검수하라.
구현 담당의 말을 믿지 말고 현재 폴더의 실제 파일과 로그를 읽어 확인하라. 어떤 파일도 수정하지 마라.

[지시서]
# 지시서 P0-04

## 목표 (3줄 이내)

유물 6종의 기존 효과에 `growth_relics`의 실험 효과를 더하는 `growth_relics_add`를 기본 꺼짐으로 구현한다.  
A 현행, `growth_relics` 교체형, `growth_relics_add` 추가형을 같은 시드 0~59와 기존 3정책으로 비교한다. 생존 정책 승률 하락의 원인이 기존 효과 소실이었다는 설명은 가설로 기록한다.

## 구현 범위 (고칠 파일과 해야 할 일, 구체적으로)

- `data/experiments.json`, `scripts/core/game_data.gd`의 `exp`, `set_experiments()`, `validate_relics()`를 수정한다. JSON 기본값과 코드 기본값에 `growth_relics_add: false`를 넣는다. 추가형은 `_base_relics`의 원래 정의에 기존 `growth_relics` 데이터를 보조 효과로 연결한다. 두 변형이 같은 실험 효과 정의를 참조하게 하고, 두 플래그가 동시에 켜진 입력은 명시적으로 거부한다. 같은 `GameData`에서 A → 교체형 → 추가형 → A로 전환해도 효과가 누적되거나 원본이 변형되지 않게 한다. 기존 6종의 원래 훅과 발동 조건은 구현 시 원본 유물 데이터에서 확인해 테스트에 명시한다.
- `scripts/core/battle_engine.gd`의 `_relic_sum()`과 `resolve_turn()`에서 기존 효과와 보조 효과를 각각 해당 훅으로 평가한다. 기존 효과의 소비 기록과 보조 효과의 턴당 소비 기록을 독립적으로 유지한다. 조건을 충족하지 않은 행동은 보조 효과의 발동 횟수를 소비하지 않아야 한다. 기존 효과가 전투 밖이나 배분 과정에서 발동하는 유물은 `RunState`의 배분·능동 유물 경로와 `GameRun`의 런 훅 경로에서도 원래 결과가 보존되는지 확인한다.
- 아래 보조 효과는 교체형과 동일한 조건·수치로 발동시킨다. 추가형의 유물 설명을 기존 표시 경로에서 읽는다면 두 효과를 모두 표시한다.

  | 유물 ID | 추가 효과 |
  |---|---|
  | `phoenix_heart` | 턴당 첫 조건 충족 화 융합에 화상 최대 2중첩을 소비해 중첩당 기본 피해 +5 |
  | `ember_shard` | 턴당 첫 개별 화 공격의 화상 +1, 최대 3중첩 |
  | `frozen_heart` | 턴당 첫 수 노출 효과 +3 |
  | `jade_whistle` | 턴당 첫 개별 풍 공격의 방해 발동 시 추가 공격 감소 3, 보스는 2 |
  | `sun_medallion` | 턴당 첫 초과 회복을 최대 6 방어로 전환. 기존 HP 상한을 적용하고 방어 전환에서 회복 훅을 다시 호출하지 않는다. |
  | `moon_pendant` | 턴당 첫 저주 소비 시 기본 피해 +3 |

- `tests/test_v13.gd`에 유물별 고정 입력 사례를 추가한다. 추가형에서 원래 효과와 보조 효과를 각각 실제 상태 변화나 발동 이벤트로 단언한다. 효과 경로가 다르면 동일 유물의 별도 사례로 확인한다. 조건 불충족, 같은 턴 재발동 차단, 다음 턴 재사용, 기존 발동 제한 보존, 예측과 실행의 결과 일치를 검사한다. 회복 사례에는 최대 HP 직전과 최대 HP 상태, 한 턴 안의 연속 회복을 포함한다. `tests/test_exp.gd`에서 기본 꺼짐, 동시 활성 거부, 반복 전환 후 A 복원을 검사한다.
- `tests/sim_exp.gd`의 `VARIANTS`에 `D_relics_add`를 추가하고 기존 `A`, `D_relics`와 함께 실행한다. `tests/sim_metrics_p0_02.gd`와 `automation/tools/aggregate_sim_p0_02.py`의 계측·집계를 재사용한다. 집계기가 기존 변형 목록을 고정하고 있다면 P0-04 비교도 받도록 확장하고 기존 호출을 보존한다. `captures/sim_p0_04/` 아래에 원자료, 명령·종료 코드가 있는 실행 로그, 집계표, 기준 대조 결과를 저장한다. 원자료로부터 승률, 전투 턴 수, 카드별 선택률, 융합 사용률, 전략 변화율, 빌드 다양성, 보상 선택률, 최대 회복량, 타임아웃 수를 재현할 수 있게 한다. 보상은 기존 정책의 첫 후보 선택으로 집계하고, 분모가 0이면 JSON에서 `null`로 기록한다.
- `docs/DEV_REPORT.md`에 실행·집계 명령, 정책별 비교표, A 대비 교체형과 추가형의 동일 시드 승패 전환 건수, 테스트 결과를 기록한다. 단일 턴의 효과 검증과 7층 전체 회차 결과를 구분한다. 프레임 시간과 화면 잘림은 실제 실행 자료를 확보했을 때만 판정한다.

## 하지 말 것

- 실험을 기본 활성화하거나 채택하지 않는다. 기존 `growth_relics`의 교체 방식, 타 실험, 기존 카드 12종·융합 6종·유물 30종, 6장 배분·최대 4행동·순서 융합을 변경하지 않는다.
- 시뮬 정책, 보상 선택 규칙, 시드 범위, 턴 제한을 바꾸거나 타임아웃 회차를 집계에서 제외하지 않는다. 기존 기준 로그를 덮어쓰지 않는다.
- `main` 및 `v13` 병합, 외부 배포, 결제, 새 유료 서비스 사용, 세이브·인증 정보·원본 에셋 삭제, `C:\game` 및 다른 프로젝트 접근을 금지한다. 무인 작업 중 영상이나 대용량 파일을 생성하지 않는다.

## 합격 기준 (각 항목은 실행 명령 또는 파일 내용으로 기계적으로 확인 가능해야 한다. 최소 3개)

아래 `ok`는 첨부 자료 기준으로 모두 `null`이다. 구현 후 증거가 확보되면 판정하고, 실제 불일치나 오류가 확인된 항목만 실패로 기록한다.

1. **설정과 회귀 격리** — `ok: null`. JSON과 코드 기본값에서 `growth_relics_add`가 `false`다. `test_exp.gd`가 동시 활성 거부와 반복 전환 후 원상 복원을 단언한다. 새 A 180판과 교체형 180판은 각각 대응하는 v1.3 기록에서 동일 시드·정책의 공통 게임 결과 필드와 일치한다.
2. **유물 6종의 이중 발동** — `ok: null`. `test_v13.gd` 실행 로그에서 6종 각각의 원래 효과와 보조 효과에 대한 단언이 통과한다. 발동 조건, 독립적인 횟수 제한, 다음 턴 초기화, 회복 상한 및 예측·실행 일치 검사도 통과한다.
3. **540판 비교 재현** — `ok: null`. 아래 PowerShell 명령으로 변형·정책 조합 9개를 실행한다. 각 조합에는 시드 0~59가 정확히 한 번씩 있어야 한다. 집계 명령의 종료 코드가 0이고, 동일 원자료를 재집계하면 보고서 표와 같은 값이 나온다.

   ```powershell
   $godot = 'C:/tools/godot/Godot_v4.7.2-stable_win64_console.exe'
   foreach ($variant in @('A', 'D_relics', 'D_relics_add')) {
       foreach ($policy in @('simple', 'greedy', 'survival')) {
           & $godot --headless --path . --script res://tests/sim_exp.gd -- "--variant=$variant" "--policy=$policy" --from=0 --to=60 --out=captures/sim_p0_04/raw --metrics=1
           if ($LASTEXITCODE -ne 0) { throw "Simulation failed for $variant/$policy" }
       }
   }
   python automation/tools/aggregate_sim_p0_02.py --input captures/sim_p0_04/raw --baseline captures/sim_v13 --out captures/sim_p0_04
   if ($LASTEXITCODE -ne 0) { throw 'Aggregation failed' }
   ```

4. **회복 및 종료 안전성** — `ok: null`. 540판의 원자료를 집계한 타임아웃 수가 0이다. 반복 회복 테스트에서 HP는 최대 HP 이하로 유지되고, `sun_medallion`의 추가 방어는 턴당 1회·최대 6이며, 회복 처리 한 건에서 해당 훅이 재진입하지 않는다. 정책별 회차 최대 회복량을 비교표에 남긴다.
5. **기존 테스트 4종** — `ok: null`. `docs/DEV_REPORT.md`의 v1.3 기준 4종을 실행한다. 각 명령의 종료 코드와 실패 건수가 0이고 출력에 `SCRIPT ERROR`, `Parse Error`, `ERROR`가 없어야 한다.

   ```powershell
   $godot = 'C:/tools/godot/Godot_v4.7.2-stable_win64_console.exe'
   foreach ($suite in @('test_runner', 'test_v1', 'test_exp', 'test_v13')) {
       & $godot --headless --path . --script "res://tests/$suite.gd"
       if ($LASTEXITCODE -ne 0) { throw "Test failed for $suite" }
   }
   ```

## 사람만 확인할 수 있는 것 (재미·몰입·조작감 — 합격 기준에 넣지 말고 따로 적는다)

- `needs_human` · **사람 확인 필요**. 실제 플레이에서 구매할 가치와 경쟁작 대신 고를 이유가 있는지, 한 판 뒤 다시 하고 싶은지 확인한다. 유물 획득 후 매 턴 순서와 융합을 고민하는 재미가 커지는지, 성장에 따라 플레이가 달라지는지, 조합 발견에 성취감이 있는지, 지루하거나 불필요한 계산이 늘어나는지도 확인한다. 몰입감과 조작감은 직접 플레이한 소감으로 기록한다.
- `needs_human` · **화면 확인 안 됨**, `ok: null`. 첨부에 추가형 실행 캡처와 프레임 시간 자료가 없다. 유물 설명을 바꿨다면 실제 실행 → 캡처 → 확인으로 두 효과의 표시와 잘림 여부를 기록하고, 프레임 시간은 측정값으로 보고한다. 이 항목은 사람의 재미 판정과 별도로 기록한다.

[관리자가 직접 돌린 테스트 결과 (신뢰 가능)]
{"test_runner": {"ok": true, "passed": 1110, "failed": 0, "errors": 0, "exit": 0, "why": ""}, "test_v1": {"ok": true, "passed": 7063, "failed": 0, "errors": 0, "exit": 0, "why": ""}, "test_exp": {"ok": true, "passed": 2933, "failed": 0, "errors": 0, "exit": 0, "why": ""}, "test_v13": {"ok": true, "passed": 1494, "failed": 0, "errors": 0, "exit": 0, "why": ""}, "test_p0_01": {"ok": true, "passed": 143, "failed": 0, "errors": 0, "exit": 0, "why": ""}, "test_p0_02": {"ok": true, "passed": 171, "failed": 0, "errors": 0, "exit": 0, "why": ""}, "test_p0_03": {"ok": true, "passed": 32, "failed": 0, "errors": 0, "exit": 0, "why": ""}}

[변경 요약 (git diff --stat)]
+
 captures/sim_p0_04/logs/aggregate.log              |     7 +
 captures/sim_p0_04/logs/aggregate_self_test.log    |     3 +
 captures/sim_p0_04/logs/test_exp.log               |    17 +
 captures/sim_p0_04/logs/test_p0_01.log             |     7 +
 captures/sim_p0_04/logs/test_p0_02.log             |     7 +
 captures/sim_p0_04/logs/test_p0_03.log             |     5 +
 captures/sim_p0_04/logs/test_runner.log            |    25 +
 captures/sim_p0_04/logs/test_v1.log                |    27 +
 captures/sim_p0_04/logs/test_v13.log               |     5 +
 captures/sim_p0_04/metrics.csv                     |  1466 ++
 captures/sim_p0_04/metrics.json                    | 16639 +++++++++++++++++++
 captures/sim_p0_04/raw/A__greedy__0_60.jsonl       |    60 +
 captures/sim_p0_04/raw/A__greedy__0_60.meta.json   |    85 +
 captures/sim_p0_04/raw/A__greedy__0_60.turns.jsonl |   760 +
 captures/sim_p0_04/raw/A__simple__0_60.jsonl       |    60 +
 captures/sim_p0_04/raw/A__simple__0_60.meta.json   |    85 +
 captures/sim_p0_04/raw/A__simple__0_60.turns.jsonl |   698 +
 captures/sim_p0_04/raw/A__survival__0_60.jsonl     |    60 +
 captures/sim_p0_04/raw/A__survival__0_60.meta.json |    85 +
 .../sim_p0_04/raw/A__survival__0_60.turns.jsonl    |  1152 ++
 .../sim_p0_04/raw/D_relics__greedy__0_60.jsonl     |    60 +
 .../sim_p0_04/raw/D_relics__greedy__0_60.meta.json |    85 +
 .../raw/D_relics__greedy__0_60.turns.jsonl         |   763 +
 .../sim_p0_04/raw/D_relics__simple__0_60.jsonl     |    60 +
 .../sim_p0_04/raw/D_relics__simple__0_60.meta.json |    85 +
 .../raw/D_relics__simple__0_60.turns.jsonl         |   712 +
 .../sim_p0_04/raw/D_relics__survival__0_60.jsonl   |    60 +
 .../raw/D_relics__survival__0_60.meta.json         |    85 +
 .../raw/D_relics__survival__0_60.turns.jsonl       |  1167 ++
 .../sim_p0_04/raw/D_relics_add__greedy__0_60.jsonl |    60 +
 .../raw/D_relics_add__greedy__0_60.meta.json       |    85 +
 .../raw/D_relics_add__greedy__0_60.turns.jsonl     |   757 +
 .../sim_p0_04/raw/D_relics_add__simple__0_60.jsonl |    60 +
 .../raw/D_relics_add__simple__0_60.meta.json       |    85 +
 .../raw/D_relics_add__simple__0_60.turns.jsonl     |   716 +
 .../raw/D_relics_add__survival__0_60.jsonl         |    60 +
 .../raw/D_relics_add__survival__0_60.meta.json     |    85 +
 .../raw/D_relics_add__survival__0_60.turns.jsonl   |  1131 ++
 data/experiments.json                              |     7 +-
 docs/DEV_REPORT.md                                 |   118 +
 scripts/core/battle_engine.gd                      |    79 +-
 scripts/core/game_data.gd                          |    88 +-
 scripts/main.gd                                    |     6 +-
 scripts/ui/battle_screen.gd                        |     2 +-
 tests/sim_exp.gd                                   |    32 +-
 tests/test_exp.gd                                  |   119 +-
 tests/test_v13.gd                                  |   657 +
 59 files changed, 29073 insertions(+), 45 deletions(-)

[읽을 자료]
- 전체 변경: C:\민규앱\123\elemental_godot\automation\runs\P0-04\attempt_1\diff.patch
- 구현 담당 보고: C:\민규앱\123\elemental_godot\automation\runs\P0-04\attempt_1\RESULT.json
- 테스트 로그: C:\민규앱\123\elemental_godot\automation\runs\P0-04\attempt_1 폴더의 test_*.txt

[판정 규칙]
- 지시서의 합격 기준을 항목별로 확인한다. 하나라도 확인되지 않으면 fail.
- 기본 규칙 데이터 기본값 변경, 기존 검사 삭제·약화, worktree 밖 변경 흔적, 지어낸 수치가 있으면 fail.
- 원화 부족 등 코드로 해결할 수 없는 이유로 진행이 불가능하면 hold.
- 재미·몰입·조작감은 판정하지 말고 needs_human 에 적는다. 자동 테스트 통과를 재미의 근거로 쓰지 않는다.
- pass 는 네가 직접 읽어 확인한 근거(파일 경로·줄·수치)를 evidence 에 2개 이상 적을 때만 가능하다.

마지막에 아래 JSON 하나만 출력하라 (다른 JSON 금지):
{"verdict": "pass|fail|hold", "criteria": [{"item": "합격 기준", "ok": true, "evidence": "확인한 파일·수치"}], "evidence": ["..."], "fixes": ["불합격 시 구체적 수정 지시"], "needs_human": ["..."]}
