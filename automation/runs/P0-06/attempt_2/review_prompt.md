너는 ELEMENTAL 프로젝트의 독립 검수자다. 구현 담당이 아래 지시서를 수행했다. 결과를 객관적으로 검수하라.
구현 담당의 말을 믿지 말고 현재 폴더의 실제 파일과 로그를 읽어 확인하라. 어떤 파일도 수정하지 마라.

[지시서]
# 지시서 P0-06

## 목표

P0-02 시뮬에 보상 선택 정책 `first`(첫 칸), `random`(무작위), `build_fit`(현재 빌드 맞춤)을 추가한다.  
같은 시드에서 A와 `D_rewards`(`growth_rewards`만 활성)를 비교해 보상 선택률과 최종 빌드 다양성을 산출한다. 옵션 생략 시 `first`를 사용한다.

## 구현 범위

- `tests/sim_exp.gd`의 `_init()`에 `--reward-policy=first|random|build_fit`을 추가하고 `_run()`으로 전달한다. 기존 `--policy`의 `simple`, `greedy`, `survival`과 독립적으로 선택하며, 알 수 없는 보상 정책은 오류와 함께 종료한다. 기존 보상 후보 배열의 순서를 보존하고 기존 `GameRun.take_reward_relic()` 경로로 적용한다. 후보가 없으면 선택과 난수 추출을 건너뛴다. 시작 유물·보물 등 여러 단계가 기존 선택 경로를 공유한다면 단계별 적용 범위를 확인해 기록하고, 비교 대상인 전투 보상 외에는 기존 선택을 유지한다.
- `first`는 기존 첫 후보를 고른다. `random`은 제시된 각 칸을 균등하게 뽑는다. 매 회차 시드로 초기화하는 보상 선택 전용 `RandomNumberGenerator`를 사용하고, A와 `D_rewards`에 같은 초기화 규칙을 적용한다. `GameRun.rng`와 전투 RNG에는 접근하지 않는다.
- `build_fit`은 `data/experiments.json`의 `growth_rewards.groups`, `survival`, `low_hp_ratio`를 A와 `D_rewards`에서 동일하게 읽는다. `hp / max_hp <= low_hp_ratio`면 생존 목록 후보를 우선하고, 그다음 후보가 속한 비유틸리티 그룹별 보유 유물 수를 합산해 가장 높은 후보를 고른다. 그룹별 집계에는 현재 `GameRun.relics`만 사용한다. 미분류 후보의 그룹 점수는 0으로 두고, 동점이면 원래 후보 순서의 앞 칸을 고른다. 활성 실험 여부, 미래 손패, 전투 결과는 선택에 사용하지 않는다.
- `tests/sim_exp.gd`의 `_note_reward()`를 활용해 P0-06 계측에서 회차별 보상 제시 순서와 성공적으로 획득한 유물 ID·칸 번호를 남긴다. 선택 실패는 성공 집계에서 제외하고 오류로 기록한다. 새 출력은 변형·전투 정책·보상 정책·시드 범위가 파일명 또는 출력 경로에 드러나게 한다. 기존 호출의 파일명과 JSONL 스키마를 유지해 P0-02 집계와 `tests/sim_opp_p0_05.gd` 호출이 계속 동작하게 한다.
- `automation/tools/aggregate_sim_p0_02.py`의 집계 방식을 재사용해 P0-06 원자료를 검산하고 CSV·JSON 표를 생성한다. 시드 0~59에서 **변형 2 × 전투 정책 3 × 보상 정책 3**, 총 18개 조합을 실행한다. 조합마다 A와 `D_rewards` 값 및 차이를 보고한다.
  - 유물별 선택률은 `획득 건수 / 제시된 보상 건수`, 칸별 선택률은 `해당 칸 선택 건수 / 해당 칸이 존재한 보상 건수`로 계산한다. 분자·분모를 함께 남기며, 분모 0은 JSON `null`, CSV 빈칸으로 기록한다.
  - 빌드 서명은 회차 종료 시점의 `relic_ids`를 ID순으로 정렬한 목록이다. 승패를 포함한 전체 종료 회차를 대상으로 고유 서명 수, 회차 수, 상위 서명별 빈도를 보고한다. 타임아웃은 별도 집계한다.
  - 승률과 전투당 턴 수, P0-02의 카드별 선택률·융합 사용률·전략 변화율을 함께 보고한다. 7층 회차 결과와 턴 단위 계측의 분모를 명시한다.
- `docs/DEV_REPORT.md`에 실제 실행 명령, 결과와 원자료 경로, 기준 로그 대조 결과를 추가한다. 아래 `ok: null`은 첨부만으로 확인할 수 없는 현재 상태다. 실행이나 파일 검산에서 실제 불일치가 드러나면 실패로 기록하고, 확인할 수 없는 항목은 `null`로 둔다.

## 하지 말 것

- `data/experiments.json`의 기본값이나 보상 후보 생성 로직을 바꾸지 않는다. `growth_relics` 등 다른 실험을 함께 켜지 않는다. 게임 UI·세이브·전투 규칙을 수정하거나 기본 규칙 채택을 결정하지 않는다.
- `captures/sim_v13/` 기준 로그를 덮어쓰지 않는다. `main`·`v13` 병합, 외부 배포, 결제, 세이브·인증 정보·원본 에셋 삭제, `C:\game` 및 다른 프로젝트 접근, 영상·대용량 파일 생성을 하지 않는다.
- 자동 정책 결과를 실제 사용자 선택이나 재미의 근거로 보고하지 않는다.

## 합격 기준

1. **기존 A 회귀 일치** (`ok: null`)  
   `godot --headless --path . --script res://tests/sim_exp.gd -- --variant=A --policy=greedy --from=0 --to=60 --out=captures/sim_p0_06/regression --metrics=1`을 실행하고 `simple`, `survival`로 반복한다. `godot`은 보고서 9.1의 콘솔 실행 파일로 대체할 수 있다. 결과를 `captures/sim_v13/A__{simple,greedy,survival}__0_60.jsonl`과 정책·시드별로 대조해 **180판 모두** 기존 회차 필드가 일치해야 한다. P0-02 추가 계측 필드는 대조에서 제외한다. 명시적 `--reward-policy=first`도 같은 회차 결과를 내야 한다.
2. **선택 정책과 난수 재현성** (`ok: null`)  
   자동 검사에서 빈 후보, 단일 후보, `first`의 첫 칸, `build_fit`의 그룹 우선·저체력 우선·동점 순서를 검증한다. `random`은 고정 시드로 반복했을 때 같은 선택열을 내고, 여러 후보가 있는 고정 입력에서 첫 칸 외 후보도 선택해야 한다. 동일 후보 목록과 동일 회차 시드에서 A와 `D_rewards`의 선택이 일치하고, 정책 호출 전후 `GameRun.rng.state`가 동일해야 한다.
3. **비교표 재생성** (`ok: null`)  
   같은 시드 범위와 `--metrics=1`을 사용해 `A|D_rewards`, `simple|greedy|survival`, `first|random|build_fit` 조합을 각각 실행한다. 보고서에 기록한 집계 명령으로 원자료에서 CSV·JSON을 다시 만들었을 때 행 순서와 값이 같아야 한다. 조합별 고유 시드 60개, 총 1,080회차, 제시 후보에 속한 획득 ID·칸, 분자·분모 및 빌드 서명별 빈도를 검산한다. 누락·중복·집계 불일치 시 집계 명령은 0이 아닌 코드로 종료해야 한다.
4. **기존 테스트 4종 통과** (`ok: null`)  
   `godot --headless --path . --script res://tests/<파일>.gd`로 `test_runner`, `test_v1`, `test_exp`, `test_v13`을 각각 실행한다. 네 실행 모두 종료 코드 0, 실패 검사 0건, `SCRIPT ERROR`·`Parse Error`·`ERROR` 0건이어야 한다. 명령과 결과를 `docs/DEV_REPORT.md`에 남긴다.
5. **실험 기본값 유지** (`ok: null`)  
   `data/experiments.json`의 `default.growth_rewards`가 `false`이고, `A`와 `D_rewards`의 유효 실험 설정 차이가 `growth_rewards` 하나인지 실행 메타데이터로 검산한다.

## 사람만 확인할 수 있는 것

- `needs_human` — 보상 선택이 매 턴의 고민과 이후 전투 방식에 영향을 주는지, 성장에 따라 플레이가 달라지는지, 조합을 발견하는 성취감이 있는지 A와 `D_rewards`를 직접 플레이해 판단한다.
- `needs_human` — 보상 선택 흐름이 조작하기 편하고 몰입을 유지하는지, 반복 계산이나 불필요한 선택이 생기는지 확인한다. 구매 가치, 재도전 의향, 경쟁작 대신 선택할 이유도 사람 플레이에서 판단한다.
- `needs_human` — 보상 화면과 영상은 첨부 자료에서 직접 확인할 수 없다. 화면 상태는 확인 안 됨으로 기록한다. 위 자동 기준의 `ok: null`은 실행 로그와 파일 검산으로 해소할 수 있다.

[관리자가 직접 돌린 테스트 결과 (신뢰 가능)]
{"test_runner": {"ok": true, "passed": 1110, "failed": 0, "errors": 0, "exit": 0, "why": ""}, "test_v1": {"ok": true, "passed": 7063, "failed": 0, "errors": 0, "exit": 0, "why": ""}, "test_exp": {"ok": true, "passed": 2933, "failed": 0, "errors": 0, "exit": 0, "why": ""}, "test_v13": {"ok": true, "passed": 1494, "failed": 0, "errors": 0, "exit": 0, "why": ""}, "test_p0_01": {"ok": true, "passed": 143, "failed": 0, "errors": 0, "exit": 0, "why": ""}, "test_p0_02": {"ok": true, "passed": 171, "failed": 0, "errors": 0, "exit": 0, "why": ""}, "test_p0_03": {"ok": true, "passed": 32, "failed": 0, "errors": 0, "exit": 0, "why": ""}, "test_p0_05": {"ok": true, "passed": 55, "failed": 0, "errors": 0, "exit": 0, "why": ""}, "test_p0_06": {"ok": true, "passed": 101, "failed": 0, "errors": 0, "exit": 0, "why": ""}}

[변경 요약 (git diff --stat)]
om__0_60.jsonl  |    60 +
 .../raw/A__survival__random__0_60.meta.json        |   196 +
 .../raw/A__survival__random__0_60.turns.jsonl      |  1131 +
 .../raw/D_rewards__greedy__build_fit__0_60.jsonl   |    60 +
 .../D_rewards__greedy__build_fit__0_60.meta.json   |   196 +
 .../D_rewards__greedy__build_fit__0_60.turns.jsonl |   762 +
 .../raw/D_rewards__greedy__first__0_60.jsonl       |    60 +
 .../raw/D_rewards__greedy__first__0_60.meta.json   |   196 +
 .../raw/D_rewards__greedy__first__0_60.turns.jsonl |   761 +
 .../raw/D_rewards__greedy__random__0_60.jsonl      |    60 +
 .../raw/D_rewards__greedy__random__0_60.meta.json  |   196 +
 .../D_rewards__greedy__random__0_60.turns.jsonl    |   764 +
 .../raw/D_rewards__simple__build_fit__0_60.jsonl   |    60 +
 .../D_rewards__simple__build_fit__0_60.meta.json   |   196 +
 .../D_rewards__simple__build_fit__0_60.turns.jsonl |   704 +
 .../raw/D_rewards__simple__first__0_60.jsonl       |    60 +
 .../raw/D_rewards__simple__first__0_60.meta.json   |   196 +
 .../raw/D_rewards__simple__first__0_60.turns.jsonl |   701 +
 .../raw/D_rewards__simple__random__0_60.jsonl      |    60 +
 .../raw/D_rewards__simple__random__0_60.meta.json  |   196 +
 .../D_rewards__simple__random__0_60.turns.jsonl    |   703 +
 .../raw/D_rewards__survival__build_fit__0_60.jsonl |    60 +
 .../D_rewards__survival__build_fit__0_60.meta.json |   196 +
 ..._rewards__survival__build_fit__0_60.turns.jsonl |  1157 +
 .../raw/D_rewards__survival__first__0_60.jsonl     |    60 +
 .../raw/D_rewards__survival__first__0_60.meta.json |   196 +
 .../D_rewards__survival__first__0_60.turns.jsonl   |  1157 +
 .../raw/D_rewards__survival__random__0_60.jsonl    |    60 +
 .../D_rewards__survival__random__0_60.meta.json    |   196 +
 .../D_rewards__survival__random__0_60.turns.jsonl  |  1133 +
 .../sim_p0_06/regression/A__greedy__0_60.jsonl     |    60 +
 .../sim_p0_06/regression/A__greedy__0_60.meta.json |   124 +
 .../regression/A__greedy__0_60.turns.jsonl         |   760 +
 .../sim_p0_06/regression/A__simple__0_60.jsonl     |    60 +
 .../sim_p0_06/regression/A__simple__0_60.meta.json |   124 +
 .../regression/A__simple__0_60.turns.jsonl         |   698 +
 .../sim_p0_06/regression/A__survival__0_60.jsonl   |    60 +
 .../regression/A__survival__0_60.meta.json         |   124 +
 .../regression/A__survival__0_60.turns.jsonl       |  1152 +
 .../sim_p0_06/regression_p0_02/baseline_check.json |   107 +
 captures/sim_p0_06/regression_p0_02/comparison.md  |    81 +
 captures/sim_p0_06/regression_p0_02/metrics.csv    |   482 +
 captures/sim_p0_06/regression_p0_02/metrics.json   |  5497 +++
 .../regression_p0_02/opportunity_check.json        |   140 +
 docs/DEV_REPORT.md                                 |   199 +
 tests/sim_exp.gd                                   |    87 +-
 tests/sim_reward_p0_06.gd                          |    91 +
 tests/test_p0_06.gd                                |   238 +
 115 files changed, 114841 insertions(+), 16 deletions(-)

[읽을 자료]
- 전체 변경: C:\민규앱\123\elemental_godot\automation\runs\P0-06\attempt_2\diff.patch
- 구현 담당 보고: C:\민규앱\123\elemental_godot\automation\runs\P0-06\attempt_2\RESULT.json
- 테스트 로그: C:\민규앱\123\elemental_godot\automation\runs\P0-06\attempt_2 폴더의 test_*.txt

[판정 규칙]
- 지시서의 합격 기준을 항목별로 확인한다. 하나라도 확인되지 않으면 fail.
- 기본 규칙 데이터 기본값 변경, 기존 검사 삭제·약화, worktree 밖 변경 흔적, 지어낸 수치가 있으면 fail.
- 원화 부족 등 코드로 해결할 수 없는 이유로 진행이 불가능하면 hold.
- 재미·몰입·조작감은 판정하지 말고 needs_human 에 적는다. 자동 테스트 통과를 재미의 근거로 쓰지 않는다.
- pass 는 네가 직접 읽어 확인한 근거(파일 경로·줄·수치)를 evidence 에 2개 이상 적을 때만 가능하다.

마지막에 아래 JSON 하나만 출력하라 (다른 JSON 금지):
{"verdict": "pass|fail|hold", "criteria": [{"item": "합격 기준", "ok": true, "evidence": "확인한 파일·수치"}], "evidence": ["..."], "fixes": ["불합격 시 구체적 수정 지시"], "needs_human": ["..."]}
