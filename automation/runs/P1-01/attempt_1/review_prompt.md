너는 ELEMENTAL 프로젝트의 독립 검수자다. 구현 담당이 아래 지시서를 수행했다. 결과를 객관적으로 검수하라.
구현 담당의 말을 믿지 말고 현재 폴더의 실제 파일과 로그를 읽어 확인하라. 어떤 파일도 수정하지 마라.

[지시서]
# 지시서 P1-01

## 목표

`slice_capture`에 개발용 `timing` 모드를 추가한다. 기본 카드 12종과 기존 융합 6종의 VFX 명중·발동, 피해 숫자 표시, HP 표시 갱신 시점을 기록한다.  
수정 전 표에서 어느 한 간격이라도 절댓값이 **0.100초를 초과한** 마법만 타이밍 수정 대상으로 삼고, 같은 조건으로 다시 측정한다.

## 구현 범위

- **`scripts/dev/slice_capture.gd`** — 기존 `_ready()`의 인자 처리와 `_go()`의 모드 분기에 `--mode=timing`을 추가한다. `_new_battle()`, `_set_hand()`, `_play_turn()`을 재사용해 마법마다 새 전투에서 한 행동만 실행한다. 실험을 모두 끈 `GameData.cards`와 `GameData.fusions`에서 대상 ID를 얻는다. 기본 배분에서 제외되는 카드도 손패에 직접 넣고, 융합은 레시피의 `a → b` 순서로 인접 슬롯에 놓아 기존 융합 경로로 실행한다.
- **측정 조건** — 1x, 기본 프레젠테이션, 고정 시드와 동일한 렌더링 조건을 사용한다. 회복은 실제 HP가 증가하도록 시전자 HP를 낮추고, 공격은 피해가 발생하고 대상이 살아남도록 픽스처를 잡는다. 방어·상태 부여 등에서 피해 숫자나 HP 변화가 발생하지 않는다면 해당 열을 `null`로 기록하고 이유를 남긴다. 발생해야 할 이벤트를 못 잡거나, 다른 행동의 이벤트가 섞이거나, 측정이 타임아웃되면 계측 오류로 처리한다.
- **`scripts/fx/spell_fx.gd`** — `SpellFx.play()`에서 각 마법이 실제로 선택하는 연출 경로를 추적한다. 투사체 접촉, 폭발 시작, 자기 대상 효과 발동 등 해당 마법의 화면상 기준점을 정하고 그 지점에 선택적 계측을 연결한다. 전용 연출, `_staged_generic()`, 대체 연출이 실제로 쓰이는지 확인한다. `on_impact` 호출 자체를 VFX 기준점으로 대신 쓰면 시차를 놓칠 수 있으므로 두 시점을 독립적으로 기록한다. 지속 연출은 최초 발동을 재고, 후속 유지·붕괴는 섞지 않는다.
- **`scripts/ui/battle_screen.gd`** — 해당 행동의 피해 숫자가 화면에 처음 표시되는 지점과 HP 바 또는 HP 라벨의 표시값이 처음 바뀌는 지점에 계측을 연결한다. `RunState.execute()`의 내부 HP 반영 시각이나 잔상 바의 보간 종료 시각은 HP 표시 시각으로 쓰지 않는다. 계측은 `timing`에서만 연결하고, 세 지점은 행동 시작을 원점으로 같은 단조 시계와 프레임 인덱스를 사용한다. 타임스탬프와 함께 대상, HP 전후 값, 숫자 종류를 기록해 적 피해와 아군 회복을 구분한다.
- **산출물** — `captures/slice/timing/`에 `timing_before.json`, `timing_after.json`, `outliers.json`을 남긴다. 전후 표에는 마법 ID, 카드·융합 구분, 실제 VFX 경로와 기준점, 각 시각·프레임, `숫자 시각 − VFX 시각`, `HP 표시 시각 − VFX 시각`을 기록한다. 양수는 UI가 뒤따른 경우다. `outliers.json`에는 수정 전 초과 ID와 간격, 수정 여부, 수정 후 간격, 남은 초과와 사유를 남긴다. 임계값은 표시용 반올림 전 값으로 비교한다. 후보가 0개면 빈 목록을 남기고 연출은 수정하지 않는다.
- **수정과 보고** — 초과가 재현된 마법만 해당 연출 또는 표시 호출의 타이밍을 국소 조정한다. `docs/DEV_REPORT.md`에 실행 명령, 조건, 전후 표 경로, 초과 목록, `equiv`와 네 테스트 결과를 추가한다. 화면 확인은 실제 Godot 실행에서 초과 항목의 기준 프레임과 숫자·HP 전환 전후를 소수의 PNG로 캡처해 확인한다. 화면 증거가 없으면 `확인 안 됨`으로 기록한다.

## 하지 말 것

- `BattleEngine`과 `RunState`의 전투 판정, 행동 순서, 피해·회복 수치, 실험 기본값을 바꾸지 않는다. 카드·융합·유물을 추가하거나 교체하지 않는다.
- 0.100초 이하인 마법의 타이밍을 바꾸지 않는다. 공통 대기나 표시 경로를 일괄 조정해 다른 마법까지 바꾸지 않는다. 계측 누락을 0초로 채우지 않는다.
- 기존 `equiv`의 비교 항목을 줄이거나 표시 차이 때문에 실제 전투 결과 비교를 완화하지 않는다.
- `main`·`v13` 병합, 외부 배포, 결제, 새 유료 서비스 도입, 세이브·인증 정보·원본 에셋 삭제, `C:\game` 또는 다른 프로젝트 접근을 하지 않는다. 영상·대용량 파일을 생성하지 않는다.

## 합격 기준

`ok`는 첨부 자료로 확인한 현재 상태다. P1-01 실행 결과가 첨부에 없으므로 아래 항목은 모두 `null`이며, 구현 후 실행 결과로 판정한다.

| criteria | 확인 방법 | ok |
|---|---|---|
| 18종 타이밍 표 생성 | 실제 렌더링으로 `slice_capture`의 `--mode=timing`을 실행한다. 전후 JSON 각각에 중복 없는 18개 ID가 있고, 실험을 끈 `GameData.cards` 12종과 `GameData.fusions` 6종의 ID 집합과 일치해야 한다. 필수 시점 누락은 0건이어야 하며, 적용 대상이 아닌 `null`에는 사유가 있어야 한다. | `null` |
| 초과 목록과 수정 범위 일치 | `outliers.json`의 ID 집합이 수정 전 표에서 두 간격 중 하나라도 `abs(간격) > 0.100`인 ID 집합과 정확히 일치해야 한다. 변경 diff의 타이밍 수정 대상은 그 집합에 속해야 한다. 수정한 항목은 수정 후 적용 가능한 두 간격 모두 0.100초 이하여야 한다. 보류한 초과는 사유와 함께 목록에 남긴다. | `null` |
| 1x·2x·즉시·중간 스킵 결과 동일 | `qa_capture`의 기존 `equiv`를 실행한다. 동일 시드와 행동 입력으로 네 경로를 모두 실행하고 기존 비교 항목 전체에서 실패 0건, 스크립트·파싱·런타임 오류 0건이어야 한다. 과거 보고서의 17/17은 이번 실행 결과와 별도로 둔다. | `null` |
| 기존 테스트 4종 통과 | 프로젝트 루트에서 `godot --headless --path . --script res://tests/<파일>`로 `test_runner.gd`, `test_v1.gd`, `test_exp.gd`, `test_v13.gd`를 각각 실행한다. 모두 종료 코드 0, 실패 0건, 스크립트·파싱·런타임 오류 0건이어야 한다. | `null` |
| 재실행 명령 기록 | `docs/DEV_REPORT.md`에 `timing`과 `equiv`의 실제 진입점, 인자, 출력 경로를 포함한 전체 명령을 남긴다. 첨부 코드맵에는 캡처 씬 경로와 인자 처리 본문이 없으므로 구현 시 저장소에서 확인한 진입점을 사용한다. | `null` |

## 사람만 확인할 수 있는 것

- `needs_human` — 첨부에는 P1-01 타이밍 표, 초과 목록, `equiv`·회귀 테스트 로그 및 실제 화면 캡처가 없어 현재 모두 확인 안 됨이다. 표와 로그는 구현 후 자동으로 검증한다. 화면은 실행 후 캡처를 직접 열어 VFX 기준점과 피해 숫자·HP 표시의 전환 프레임을 확인한다.
- 플레이에서 명중과 숫자·HP 반응이 한 타격으로 읽히는지, 타격감·소리·몰입·조작감이 자연스러운지는 사람 확인이 필요하다.
- 구매 가치, 재플레이 의향, 매 턴 고민의 재미, 성장에 따른 플레이 변화, 조합 발견의 성취감, 경쟁작 대신 고를 이유, 지루하거나 불필요한 요소는 사람 확인이 필요하다. 이번 타이밍 표와 동등성 QA로 판정하지 않는다.

[관리자가 직접 돌린 테스트 결과 (신뢰 가능)]
{"test_runner": {"ok": true, "passed": 1110, "failed": 0, "errors": 0, "exit": 0, "why": ""}, "test_v1": {"ok": true, "passed": 7063, "failed": 0, "errors": 0, "exit": 0, "why": ""}, "test_exp": {"ok": true, "passed": 2933, "failed": 0, "errors": 0, "exit": 0, "why": ""}, "test_v13": {"ok": true, "passed": 1494, "failed": 0, "errors": 0, "exit": 0, "why": ""}, "test_p0_01": {"ok": true, "passed": 143, "failed": 0, "errors": 0, "exit": 0, "why": ""}, "test_p0_02": {"ok": true, "passed": 171, "failed": 0, "errors": 0, "exit": 0, "why": ""}, "test_p0_03": {"ok": true, "passed": 32, "failed": 0, "errors": 0, "exit": 0, "why": ""}, "test_p0_05": {"ok": true, "passed": 55, "failed": 0, "errors": 0, "exit": 0, "why": ""}, "test_p0_06": {"ok": true, "passed": 101, "failed": 0, "errors": 0, "exit": 0, "why": ""}, "test_p1_01": {"ok": true, "passed": 333, "failed": 0, "errors": 0, "exit": 0, "why": ""}}

[변경 요약 (git diff --stat)]
captures/slice/timing/_slice_timing_after.txt      |   19 +
 .../slice/timing/_slice_timing_shots_after.txt     |    2 +
 .../slice/timing/_slice_timing_shots_before.txt    |    2 +
 captures/slice/timing/equiv/_qa_equiv.txt          |   22 +
 captures/slice/timing/logs/test_exp.log            |   15 +
 captures/slice/timing/logs/test_p0_01.log          |    5 +
 captures/slice/timing/logs/test_p0_02.log          |    5 +
 captures/slice/timing/logs/test_p0_03.log          |    3 +
 captures/slice/timing/logs/test_p0_05.log          |    3 +
 captures/slice/timing/logs/test_p0_06.log          |    3 +
 captures/slice/timing/logs/test_p1_01.log          |    3 +
 captures/slice/timing/logs/test_runner.log         |   23 +
 captures/slice/timing/logs/test_v1.log             |   25 +
 captures/slice/timing/logs/test_v13.log            |    3 +
 captures/slice/timing/outliers.json                |  137 ++
 captures/slice/timing/run_after.log                |   22 +
 captures/slice/timing/run_before.log               |   22 +
 captures/slice/timing/run_equiv.log                |   25 +
 captures/slice/timing/run_shots_after.log          |    5 +
 captures/slice/timing/shots_after.json             |  172 ++
 captures/slice/timing/shots_before.json            |  172 ++
 captures/slice/timing/timing_after.json            | 2404 ++++++++++++++++++++
 captures/slice/timing/timing_before.json           | 2402 +++++++++++++++++++
 docs/DEV_REPORT.md                                 |  129 ++
 scripts/dev/slice_capture.gd                       |  461 +++-
 scripts/fx/spell_fx.gd                             |   95 +-
 scripts/ui/battle_screen.gd                        |   26 +-
 tests/test_p1_01.gd                                |  167 ++
 28 files changed, 6356 insertions(+), 16 deletions(-)

[읽을 자료]
- 전체 변경: C:\민규앱\123\elemental_godot\automation\runs\P1-01\attempt_1\diff.patch
- 구현 담당 보고: C:\민규앱\123\elemental_godot\automation\runs\P1-01\attempt_1\RESULT.json
- 테스트 로그: C:\민규앱\123\elemental_godot\automation\runs\P1-01\attempt_1 폴더의 test_*.txt

[판정 규칙]
- 지시서의 합격 기준을 항목별로 확인한다. 하나라도 확인되지 않으면 fail.
- 기본 규칙 데이터 기본값 변경, 기존 검사 삭제·약화, worktree 밖 변경 흔적, 지어낸 수치가 있으면 fail.
- 원화 부족 등 코드로 해결할 수 없는 이유로 진행이 불가능하면 hold.
- 재미·몰입·조작감은 판정하지 말고 needs_human 에 적는다. 자동 테스트 통과를 재미의 근거로 쓰지 않는다.
- pass 는 네가 직접 읽어 확인한 근거(파일 경로·줄·수치)를 evidence 에 2개 이상 적을 때만 가능하다.

마지막에 아래 JSON 하나만 출력하라 (다른 JSON 금지):
{"verdict": "pass|fail|hold", "criteria": [{"item": "합격 기준", "ok": true, "evidence": "확인한 파일·수치"}], "evidence": ["..."], "fixes": ["불합격 시 구체적 수정 지시"], "needs_human": ["..."]}
