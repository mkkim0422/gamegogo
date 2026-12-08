너는 ELEMENTAL 프로젝트의 독립 검수자다. 구현 담당이 아래 지시서를 수행했다. 결과를 객관적으로 검수하라.
구현 담당의 말을 믿지 말고 현재 폴더의 실제 파일과 로그를 읽어 확인하라. 어떤 파일도 수정하지 마라.

[지시서]
# 지시서 P0-05

## 목표 (3줄 이내)

1지역 7층 전체 회차를 시드 0~199 × `simple`, `greedy`, `survival` 정책으로 실행해 A 현행, 화염 폭풍 공격 감소 8/6, 공격 감소 6/4를 비교한다.  
화염 폭풍이 실제 선택지로 쓰이면서 집중 화염과 다른 융합도 선택되는 쪽을 추천한다. 근거가 엇갈리면 판단을 보류하고 기본값은 그대로 둔다.

## 구현 범위 (고칠 파일과 해야 할 일, 구체적으로)

- `tests/sim_exp.gd`의 `VARIANTS`에 `F_roles_6_4`를 추가한다. A는 실험을 모두 끈 상태, 기존 `F_roles`는 화염 폭풍(`fire_wind`) 기본 피해 44와 일반·정예/보스 공격 감소 8/6이다. 신규 변형은 같은 피해 44에 감소 6/4만 적용한다. 신규 변형의 실행용 `GameData` 인스턴스에서 `exp_def["fusion_roles"]["fire_wind"]`의 `attack_reduce`와 `attack_reduce_boss`만 덮어쓴 뒤 `set_experiments()`로 `fusion_roles`를 켠다. 설정 실패 시 실행을 중단하고, 기존 `F_roles` 및 A에 덮어쓴 값이 남지 않도록 변형별로 새 인스턴스를 사용한다.
- 기존 `_plan_for()`와 `_run()` 경로로 9개 조합을 실행한다. 시드, 정책 점수·동점 처리, 시작 조건, 경로·보상 선택 로직을 동일하게 사용한다. 아래 PowerShell 명령으로 실행하고 실패하거나 끝나지 않은 회차는 해당 조합과 시드를 기록한다.

  ```powershell
  $godot = 'C:/tools/godot/Godot_v4.7.2-stable_win64_console.exe'
  foreach ($variant in @('A', 'F_roles', 'F_roles_6_4')) {
      foreach ($policy in @('simple', 'greedy', 'survival')) {
          & $godot --headless --path . --script res://tests/sim_exp.gd -- "--variant=$variant" "--policy=$policy" --from=0 --to=200 --out=captures/sim_p0_05/raw --metrics=1
          if ($LASTEXITCODE -ne 0) { throw "Simulation failed for $variant / $policy" }
      }
  }
  ```

- `automation/tools/aggregate_sim_p0_02.py`의 기존 집계와 A 회귀 대조를 재사용한다. 새 변형이나 200시드 입력을 처리하지 못하는 경우에만 해당 부분을 수정하고 기존 입력도 계속 지원한다. `docs/DEV_REPORT.md`에 변형×정책 9행 표를 추가한다. 각 행에 완주 결과, 승리 수/200·승률, 화염 폭풍·집중 화염 선택 수와 전체 융합 선택 중 각각의 비중을 적는다. 집중 화염 ID는 로드된 레시피에서 확인한다. 분모가 0이면 비중은 `null`로 기록한다. 같은 시드의 승→패·패→승, 전투 턴 수, 카드별 선택률, 융합별 사용률, 전략 변화율, 빌드 다양성, 보상 선택률은 기존 계측 정의와 분모를 명시해 함께 보고한다. 프레임 시간과 화면은 이번 헤드리스 실행에서 확인 안 됨으로 기록한다.
- 강제 정답 여부는 융합 전체에서 차지하는 비중과 **두 융합이 모두 가능한 턴에서의 선택**을 함께 본다. `tests/sim_audit_p0_03.gd`의 `fuse_opportunities()`와 P0-02 턴 계측을 재사용해 동시 기회 턴 수, 각 융합을 계획에 넣은 턴 수, 둘 다 선택한 턴 수, 둘 다 선택하지 않은 턴 수를 정책별·보스 여부별로 집계한다. 단일 턴 집계를 전체 회차 결과와 구분해 보고한다. 6/4에서도 화염 폭풍이 쓰이고 동시 기회에서 선택 편중이 줄어드는지, 그 과정에서 같은 시드의 승패와 전투 턴 수가 어떻게 달라지는지 근거로 추천한다. 기회가 적거나 정책별 결과가 엇갈리면 그 한계를 적는다.

## 하지 말 것

- `data/experiments.json`의 `default`와 기존 8/6 정의, 기본 전투 규칙, 카드·융합·유물 구성, UI·VFX를 변경하지 않는다. 추천안을 기본으로 채택하지 않는다.
- 본 세이브·인증 정보·원본 에셋을 삭제하거나 수정하지 않는다. `main` / `v13` 병합, 외부 배포, 결제, 새 유료 서비스 사용, `C:\game` 및 다른 프로젝트 접근, 영상·대용량 파일 생성을 하지 않는다.

## 합격 기준 (각 항목은 실행 명령 또는 파일 내용으로 기계적으로 확인 가능해야 한다. 최소 3개)

- `criteria.complete_runs` (`ok: null`, 실행 확인 안 됨) — `captures/sim_p0_05/raw`의 회차 JSONL에 변형×정책별 시드 0~199가 정확히 한 번씩 있어야 한다. 총 1,800행이며 누락·중복·타임아웃은 0건이어야 한다.
- `criteria.comparison` (`ok: null`, 결과 확인 안 됨) — `docs/DEV_REPORT.md`의 비교표 9행에서 승리 수, 승률, 두 융합의 선택 수와 비중이 원자료 재집계와 일치해야 한다. 동시 기회 분모는 양쪽 모두 선택, 화염 폭풍만 선택, 집중 화염만 선택, 양쪽 미선택 건수의 합과 일치해야 한다. 추천 또는 판단 보류 사유에는 해당 정책의 수치를 인용한다.
- `criteria.defaults` (`ok: null`, 변경 후 상태 확인 안 됨) — 작업 시작본과 완료본의 `data/experiments.json`이 동일하고 `default.fusion_roles`는 `false`여야 한다. 실행 메타 또는 실효 레시피 검사에서 두 실험의 피해는 모두 44이고 감소 필드만 8/6과 6/4로 달라야 한다. A의 시드 0~59 × 3정책은 `captures/sim_v13` 기준 원자료와 기존 P0-02 회귀 비교 필드에서 일치해야 한다. 집계 명령과 종료 코드를 보고서에 남긴다.
- `criteria.regression_tests` (`ok: null`, 재실행 확인 안 됨) — 위와 같은 `$godot`으로 아래 네 스크립트를 실행한다. 각각 종료 코드 0, 실패 0건, `SCRIPT ERROR`·`Parse Error`·`ERROR` 0건을 로그와 보고서에서 확인할 수 있어야 한다.

  ```powershell
  foreach ($test in @('test_runner', 'test_v1', 'test_exp', 'test_v13')) {
      & $godot --headless --path . --script "res://tests/$test.gd"
      if ($LASTEXITCODE -ne 0) { throw "Test failed for $test" }
  }
  ```

## 사람만 확인할 수 있는 것 (재미·몰입·조작감 — 합격 기준에 넣지 말고 따로 적는다)

- `needs_human` — 같은 시드에서 8/6과 6/4를 직접 플레이해 화염 폭풍의 공격 감소를 체감하는지, 집중 화염과 고민해서 고르는지, 상황과 성장에 따라 선택이 달라지는지 확인한다. 조합 발견의 성취감, 반복 계산의 피로, 몰입·조작감·타격감·소리·그림의 인상도 사람 확인 필요로 남긴다.
- `needs_human` — 돈을 내고 살 가치, 한 판 뒤 다시 하고 싶은지, 경쟁작 대신 고를 이유는 사람 확인 필요다. 첨부에 없는 실제 화면·이미지는 확인 안 됨으로 기록한다.

[관리자가 직접 돌린 테스트 결과 (신뢰 가능)]
{"test_runner": {"ok": true, "passed": 1110, "failed": 0, "errors": 0, "exit": 0, "why": ""}, "test_v1": {"ok": true, "passed": 7063, "failed": 0, "errors": 0, "exit": 0, "why": ""}, "test_exp": {"ok": true, "passed": 2933, "failed": 0, "errors": 0, "exit": 0, "why": ""}, "test_v13": {"ok": true, "passed": 1494, "failed": 0, "errors": 0, "exit": 0, "why": ""}, "test_p0_01": {"ok": true, "passed": 143, "failed": 0, "errors": 0, "exit": 0, "why": ""}, "test_p0_02": {"ok": true, "passed": 171, "failed": 0, "errors": 0, "exit": 0, "why": ""}, "test_p0_03": {"ok": true, "passed": 32, "failed": 0, "errors": 0, "exit": 0, "why": ""}, "test_p0_05": {"ok": true, "passed": 55, "failed": 0, "errors": 0, "exit": 0, "why": ""}}

[변경 요약 (git diff --stat)]
 captures/sim_p0_05/logs/aggregate_self_test.log    |     1 +
 captures/sim_p0_05/logs/opportunity.log            |     5 +
 captures/sim_p0_05/logs/report.log                 |    18 +
 captures/sim_p0_05/logs/test_exp.log               |    19 +
 captures/sim_p0_05/logs/test_p0_01.log             |     9 +
 captures/sim_p0_05/logs/test_p0_02.log             |     9 +
 captures/sim_p0_05/logs/test_p0_03.log             |     7 +
 captures/sim_p0_05/logs/test_p0_05.log             |     5 +
 captures/sim_p0_05/logs/test_runner.log            |    27 +
 captures/sim_p0_05/logs/test_v1.log                |    29 +
 captures/sim_p0_05/logs/test_v13.log               |     7 +
 captures/sim_p0_05/metrics.csv                     |  2577 ++
 captures/sim_p0_05/metrics.json                    | 28860 +++++++++++++++++++
 captures/sim_p0_05/opportunity.json                |   398 +
 captures/sim_p0_05/p0_05_summary.json              |   995 +
 captures/sim_p0_05/p0_05_tables.md                 |    62 +
 captures/sim_p0_05/raw/A__greedy__0_200.jsonl      |   200 +
 captures/sim_p0_05/raw/A__greedy__0_200.meta.json  |   124 +
 .../sim_p0_05/raw/A__greedy__0_200.turns.jsonl     |  2530 ++
 captures/sim_p0_05/raw/A__simple__0_200.jsonl      |   200 +
 captures/sim_p0_05/raw/A__simple__0_200.meta.json  |   124 +
 .../sim_p0_05/raw/A__simple__0_200.turns.jsonl     |  2273 ++
 captures/sim_p0_05/raw/A__survival__0_200.jsonl    |   200 +
 .../sim_p0_05/raw/A__survival__0_200.meta.json     |   124 +
 .../sim_p0_05/raw/A__survival__0_200.turns.jsonl   |  3844 +++
 .../sim_p0_05/raw/F_roles_6_4__greedy__0_200.jsonl |   200 +
 .../raw/F_roles_6_4__greedy__0_200.meta.json       |   131 +
 .../raw/F_roles_6_4__greedy__0_200.turns.jsonl     |  2532 ++
 .../sim_p0_05/raw/F_roles_6_4__simple__0_200.jsonl |   200 +
 .../raw/F_roles_6_4__simple__0_200.meta.json       |   131 +
 .../raw/F_roles_6_4__simple__0_200.turns.jsonl     |  2293 ++
 .../raw/F_roles_6_4__survival__0_200.jsonl         |   200 +
 .../raw/F_roles_6_4__survival__0_200.meta.json     |   131 +
 .../raw/F_roles_6_4__survival__0_200.turns.jsonl   |  3816 +++
 .../sim_p0_05/raw/F_roles__greedy__0_200.jsonl     |   200 +
 .../sim_p0_05/raw/F_roles__greedy__0_200.meta.json |   124 +
 .../raw/F_roles__greedy__0_200.turns.jsonl         |  2531 ++
 .../sim_p0_05/raw/F_roles__simple__0_200.jsonl     |   200 +
 .../sim_p0_05/raw/F_roles__simple__0_200.meta.json |   124 +
 .../raw/F_roles__simple__0_200.turns.jsonl         |  2300 ++
 .../sim_p0_05/raw/F_roles__survival__0_200.jsonl   |   200 +
 .../raw/F_roles__survival__0_200.meta.json         |   124 +
 .../raw/F_roles__survival__0_200.turns.jsonl       |  3730 +++
 docs/DEV_REPORT.md                                 |   260 +
 tests/sim_exp.gd                                   |    89 +-
 tests/sim_opp_p0_05.gd                             |   164 +
 tests/test_p0_05.gd                                |   139 +
 60 files changed, 63183 insertions(+), 9 deletions(-)

[읽을 자료]
- 전체 변경: C:\민규앱\123\elemental_godot\automation\runs\P0-05\attempt_1\diff.patch
- 구현 담당 보고: C:\민규앱\123\elemental_godot\automation\runs\P0-05\attempt_1\RESULT.json
- 테스트 로그: C:\민규앱\123\elemental_godot\automation\runs\P0-05\attempt_1 폴더의 test_*.txt

[판정 규칙]
- 지시서의 합격 기준을 항목별로 확인한다. 하나라도 확인되지 않으면 fail.
- 기본 규칙 데이터 기본값 변경, 기존 검사 삭제·약화, worktree 밖 변경 흔적, 지어낸 수치가 있으면 fail.
- 원화 부족 등 코드로 해결할 수 없는 이유로 진행이 불가능하면 hold.
- 재미·몰입·조작감은 판정하지 말고 needs_human 에 적는다. 자동 테스트 통과를 재미의 근거로 쓰지 않는다.
- pass 는 네가 직접 읽어 확인한 근거(파일 경로·줄·수치)를 evidence 에 2개 이상 적을 때만 가능하다.

마지막에 아래 JSON 하나만 출력하라 (다른 JSON 금지):
{"verdict": "pass|fail|hold", "criteria": [{"item": "합격 기준", "ok": true, "evidence": "확인한 파일·수치"}], "evidence": ["..."], "fixes": ["불합격 시 구체적 수정 지시"], "needs_human": ["..."]}
