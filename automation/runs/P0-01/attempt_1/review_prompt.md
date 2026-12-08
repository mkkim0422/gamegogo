너는 ELEMENTAL 프로젝트의 독립 검수자다. 구현 담당이 아래 지시서를 수행했다. 결과를 객관적으로 검수하라.
구현 담당의 말을 믿지 말고 현재 폴더의 실제 파일과 로그를 읽어 확인하라. 어떤 파일도 수정하지 마라.

[지시서]
# 지시서 P0-01
## 목표
예측 간단 모드(`detailed_preview == false`)에서 행동 칸에 기본 수치만 표시되어 약점(×1.25) 발동 여부를 칸에서 바로 알 수 없는 문제를 해결한다.
추가 계산 숫자 없이 약점 원소 공격 칸에만 짧은 `'약점'` 표시를 붙여 플레이어의 반복 계산 노동을 줄인다.
상세 모드(`detailed_preview == true`)와 손패 카드 표시, 전투 판정 규칙은 변경하지 않는다.

## 구현 범위
1. **`scripts/ui/battle_screen.gd` — 간단 모드 행동 칸 약점 표시 추가**
   - `_refresh_slot(i: int, pv: Dictionary, row: Array)`의 `match act["kind"]:` 중 기본 분기(`_:` — `"card"` 및 `"fusion"`)에서 `detailed_preview == false`일 때 기존 `effect_text(src)` 대신 전용 보조 함수(예: `_simple_slot_text(src, st.enemy_element)`)를 사용한다.
   - `effect_text(src, up := 0)` 자체는 `_refresh_card()`, 융합 버튼 툴팁(`refresh`), 융합 토스트(`on_fuse`)에서 공용으로 쓰이므로 수정하지 않는다.
   - 약점 판정 조건: `src.get("effect", "") in ["damage", "expose_damage"]`이고 `data.is_weak(src.get("element", ""), st.enemy_element)`가 참일 때만 `effect_text(src)` 뒤에 `" · 약점"`(또는 `" 약점"`)을 붙인다.
   - 색상 처리: 간단 모드 약점 공격 칸이면서 `not pe.is_empty()`일 때는 `val_l` 색상을 `C.C_GOLD_HI`로 구분할 수 있으나, 처치 후 미실행 칸(`pe.is_empty()`)의 `C.C_DIM` 처리와 충돌하지 않게 유지한다.
   - 비대상 칸 유지: `"wait"`, `"guard"`, `"fusion_hold"` 분기 및 비공격 효과(`"heal"`, `"guard"`, `"expose"`, `"cleanse"`, `"guard_heal"`) 칸에는 `'약점'`을 붙이지 않는다.
   - 잘림 방지: `slot_nodes[i]["val"]`의 현재 폭(`206`px, `font_size = 21`, `clip_text = true`)에서 가장 긴 문자열(예: `"피해 46 · 방해 8 · 약점"`, `"노출 8 후 피해 32 · 약점"`)이 잘리지 않는지 확인하고, 잘릴 경우 구분자 축약(`" · 약점"` → `" 약점"`) 또는 라벨 폭/배치를 `SLOT_W`(`272`px) 안에서 조정한다.
   - 상세 모드 유지: `detailed_preview == true` 분기(`event_text(pe)`)는 일절 수정하지 않는다.
   - 참고(저항 규칙): 현재 `data/rules.json`, `scripts/core/game_data.gd`, `scripts/core/battle_engine.gd`에는 `weakness`(`weakness_multiplier: 1.25`)만 존재하고 저항 규칙·데이터가 없으므로 저항 규칙이나 데이터 필드를 새로 만들지 않는다.

2. **`tests/test_v13.gd`(또는 전용 테스트 스크립트 추가 후 기존 테스트 유지) — 간단/상세 모드 칸 표시 자동 검사**
   - `BattleScreen`(`res://scripts/ui/battle_screen.gd`)을 실제 `SceneTree`에 추가해 `setup` 및 `refresh()` 후 `slot_nodes[i]["val"].text`를 검증하는 테스트를 추가한다.
   - 검증 케이스:
     - 간단 모드(`detailed_preview == false`)에서 약점 원소 공격 카드(예: `undead_knight`(dark) 상대 `purify`(light, `damage`), `lava_golem`(earth) 상대 `blade`(wind, `damage`), `flame_beast`(fire) 상대 `wave`(water, `damage`)) 및 약점 원소 공격 융합(예: `flame_beast` 상대 `water|earth` `침식 붕괴`(`expose_damage`)) 칸의 `val.text`에 `"약점"`이 포함됨.
     - 간단 모드에서 비약점 원소 공격 카드(예: `undead_knight` 상대 `fireball`), 약점 원소이지만 공격이 아닌 카드(예: `undead_knight` 상대 `heal`(light, `heal`), `flame_beast` 상대 `erosion`(water, `expose`)), `guard`(기본 방어), `wait`(빈 칸), `fusion_hold`(융합 첫 칸) 칸의 `val.text`에는 `"약점"`이 포함되지 않음.
     - 손패 카드(`cards[i]`) 텍스트에는 `"약점"`이 붙지 않음.
     - `_toggle_preview()`로 상세 모드(`detailed_preview == true`) 전환 시 `slot_nodes[i]["val"].text`가 기존 `event_text(pe)` 결과와 일치해 변경되지 않음을 검증.

3. **화면 캡처 확인 (`scripts/dev/slice_capture.gd` 활용)**
   - 약점 원소 공격이 포함된 손패로 720p/1080p에서 간단 모드 및 상세 모드 화면을 캡처해 행동 칸 텍스트 잘림·겹침이 없는지 확인한다. (무인 실행 중 영상/대용량 파일은 생성하지 않는다.)

## 하지 말 것
- `data/rules.json`, `scripts/core/game_data.gd`, `scripts/core/battle_engine.gd`에 없는 "저항" 전투 규칙·배율·데이터를 새로 추가하지 말 것.
- `effect_text()`를 직접 고쳐 손패 카드(`CardView`)에 `'약점'`이나 실제 피해량이 노출되게 하지 말 것.
- 상세 모드(`event_text()`)의 문자열 형식이나 `detailed_preview` 기본값(`false`)을 바꾸지 말 것.
- `main` / `v13` 병합, 세이브/원본 에셋 삭제, `C:\game` 및 외부 프로젝트 접근 금지.

## 합격 기준
1. **신규/확장 테스트 통과**: `C:/tools/godot/Godot_v4.7.2-stable_win64_console.exe --headless --path . --script res://tests/test_v13.gd` (또는 UI 테스트 분리 시 해당 스크립트 포함) 실행 시 종료 코드 `0`, `failed == 0`이며, 간단 모드 약점 공격 칸 표시·비약점/비공격/기본방어/대기/융합대기 칸 미표시·손패 미표시·상세 모드 불변 4개 조건을 모두 검증한다.
2. **기존 테스트 4종 전부 통과**: 아래 4개 명령이 모두 종료 코드 `0`, `failed == 0`, `SCRIPT ERROR`/`Parse Error`/`ERROR` 0건으로 통과한다.
   - `C:/tools/godot/Godot_v4.7.2-stable_win64_console.exe --headless --path . --script res://tests/test_runner.gd`
   - `C:/tools/godot/Godot_v4.7.2-stable_win64_console.exe --headless --path . --script res://tests/test_v1.gd`
   - `C:/tools/godot/Godot_v4.7.2-stable_win64_console.exe --headless --path . --script res://tests/test_exp.gd`
   - `C:/tools/godot/Godot_v4.7.2-stable_win64_console.exe --headless --path . --script res://tests/test_v13.gd`
3. **상세 모드·핵심 규칙 무변경 확인**: `scripts/ui/battle_screen.gd`에서 `event_text()` 및 `detailed_preview` 초기값(`false`)이 변경되지 않았고, `scripts/core/` 및 `data/`에 전투 판정 변경이 없음을 `git diff`로 확인한다.
4. **화면 캡처(잘림 없음) 확인**: `C:/tools/godot/Godot_v4.7.2-stable_win64_console.exe --path . --resolution 1280x720 res://scenes/slice.tscn -- --mode=ui --out=captures/p0_01_720p` (및 필요 시 `1920x1080`) 실행 후 생성된 PNG에서 행동 칸 `'약점'` 표기가 잘리거나 인접 UI와 겹치지 않음을 확인한다.

## 사람만 확인할 수 있는 것
- 간단 모드 칸에 `'약점'` 표시를 붙였을 때 플레이어가 턴 계획을 짤 때 계산 피로가 실제로 줄어드는지, 아니면 상세 모드 없이도 충분한 재미와 직관성이 느껴지는지.
- `'약점'` 글자의 색·위치·시인성이 전투 화면 전체에서 눈에 잘 들어오고 거슬리지 않는지.


[관리자가 직접 돌린 테스트 결과 (신뢰 가능)]
{"test_runner": {"ok": true, "passed": 1110, "failed": 0, "errors": 0, "exit": 0, "why": ""}, "test_v1": {"ok": true, "passed": 7063, "failed": 0, "errors": 0, "exit": 0, "why": ""}, "test_exp": {"ok": true, "passed": 2386, "failed": 0, "errors": 0, "exit": 0, "why": ""}, "test_v13": {"ok": true, "passed": 1020, "failed": 0, "errors": 0, "exit": 0, "why": ""}, "test_p0_01": {"ok": true, "passed": 143, "failed": 0, "errors": 0, "exit": 0, "why": ""}}

[변경 요약 (git diff --stat)]
captures/p0_01_1080p/_slice_ui.txt |   4 +
 captures/p0_01_720p/_slice_ui.txt  |   4 +
 scripts/dev/slice_capture.gd       |  37 ++++++-
 scripts/ui/battle_screen.gd        |  19 +++-
 tests/test_p0_01.gd                | 216 +++++++++++++++++++++++++++++++++++++
 5 files changed, 277 insertions(+), 3 deletions(-)

[읽을 자료]
- 전체 변경: C:\민규앱\123\elemental_godot\automation\runs\P0-01\attempt_1\diff.patch
- 구현 담당 보고: C:\민규앱\123\elemental_godot\automation\runs\P0-01\attempt_1\RESULT.json
- 테스트 로그: C:\민규앱\123\elemental_godot\automation\runs\P0-01\attempt_1 폴더의 test_*.txt

[판정 규칙]
- 지시서의 합격 기준을 항목별로 확인한다. 하나라도 확인되지 않으면 fail.
- 기본 규칙 데이터 기본값 변경, 기존 검사 삭제·약화, worktree 밖 변경 흔적, 지어낸 수치가 있으면 fail.
- 원화 부족 등 코드로 해결할 수 없는 이유로 진행이 불가능하면 hold.
- 재미·몰입·조작감은 판정하지 말고 needs_human 에 적는다. 자동 테스트 통과를 재미의 근거로 쓰지 않는다.
- pass 는 네가 직접 읽어 확인한 근거(파일 경로·줄·수치)를 evidence 에 2개 이상 적을 때만 가능하다.

마지막에 아래 JSON 하나만 출력하라 (다른 JSON 금지):
{"verdict": "pass|fail|hold", "criteria": [{"item": "합격 기준", "ok": true, "evidence": "확인한 파일·수치"}], "evidence": ["..."], "fixes": ["불합격 시 구체적 수정 지시"], "needs_human": ["..."]}
