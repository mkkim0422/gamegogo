# ELEMENTAL 무인 개발 아침 보고서

작성: 2026-12-09 06:33:02

## 실행
- 시작 2026-12-09 00:50:00 / 종료 2026-12-09 06:33:02
- 중단 사유: 시간 한도 (6.0시간)
- 에이전트 순서: 지시 codex>gemini>claude / 검수 gemini>claude>codex / 최종 codex>gemini>claude / 개발: claude -p
- AI 사용: claude(개발) 8회 234분, gemini 4회 14분, codex 6회 5분, claude 5회 38분
- 사용량 제한에 걸린 에이전트: gemini
- 브랜치: night/auto (worktree C:\민규앱\123\elemental_night) — main·v13 에 병합하지 않았다
- 디스크 여유: 14.8GB

## 빌드
- 최신 빌드: C:\민규앱\123\elemental_godot\automation\builds\latest\ELEMENTAL_night.exe (커밋 ca9e527, 2026-12-09 06:33:02)
- 이전 정상 빌드: C:\민규앱\123\elemental_godot\automation\builds\prev_good\ELEMENTAL_alpha.exe (v1.3 커밋 2c3c29b)

## 작업 현황
| ID | 우선 | 제목 | 상태 | 시도 | 커밋 | 비고 |
|---|---|---|---|---|---|---|
| P0-01 | P0 | 간단 모드 행동 칸에 약점·저항 표시 | 검수 통과 | 1 | c91f83f5 | 검수자 gemini |
| P0-02 | P0 | 시뮬 지표 확장: 카드 사용률·전략 변화율·빌드 다양성 | 검수 통과 | 1 | 8954b664 | 검수자 gemini |
| P0-03 | P0 | 카드 12종·융합 6종 감사 보고서 | 검수 통과 | 1 | 19d28c0f | 검수자 gemini |
| P0-04 | P0 | 유물 실험 재설계: 교체가 아닌 추가 방식 | 검수 통과 | 1 | 49413314 | 검수자 claude (Claude 자체 검수 — 독립 검수 아님) |
| P0-05 | P0 | fusion_roles 200시드 확대 검증 | 검수 통과 | 1 | 272ec0d5 | 검수자 claude (Claude 자체 검수 — 독립 검수 아님) |
| P0-06 | P0 | 보상 실험 검증: 사람처럼 고르는 정책 추가 | 검수 통과 | 2 | 79e70dbe | 검수자 claude (Claude 자체 검수 — 독립 검수 아님) |
| P1-01 | P1 | 명중 타이밍 점검 도구 | 검수 통과 | 1 | ca9e5272 | 검수자 claude (Claude 자체 검수 — 독립 검수 아님) |
| P1-02 | P1 | 몬스터별 공략 실험: 망자의 기사 기믹 | 미전달 | 0 |  |  |
| P1-M1 | P1 | 관절 모션 (주인공·몬스터 4종) | 보류 | 0 |  | 원화 필요 — 공격·피격 자세 그림이 없어 코드만으로 만들 수 없음. 기존 후보(골렘 관절 공격, mesh 리그)는 v1.3 검수에서 불합격 |
| P1-V1 | P1 | 원소별 독립 VFX 16종 | 보류 | 0 |  | 원화 필요 — 독립 원본이 있는 것은 화염구·폭풍 칼날뿐 |
| P1-R1 | P1 | Steam 경쟁작 조사 (성공·실패 요인, 리뷰, 매출 추정) | 미전달 | 0 |  |  |

## 작업별 검수 결과

### P0-01 간단 모드 행동 칸에 약점·저항 표시 — 검수 통과
- 1회차: 게이트 통과 / 검수(-) pass
  - 근거: scripts/ui/battle_screen.gd L125(detailed_preview := false), L858-862(_refresh_slot), L905-925(effect_text), L929-948(_slot_weak, _simple_slot_text, _label_text_width), L951-966(event_text) 직접 확인
  - 근거: tests/test_slot_weak.gd 직접 실행 결과: exit 0, RESULT: 112 passed, 0 failed, INFO 폭 측정 '피해 46 · 방해 8 · 약점' 200.0/206.0 및 '노출 8 후 피해 32 약점' 201.0/206.0
  - 근거: git -C C:/민규앱/123/elemental_night status --short 및 git diff HEAD -- scripts/core data tests/test_v13.gd 확인 (코어/데이터/test_v13 변경 0건)
  - 근거: automation/runs/P0-01/attempt_1/test_test_runner.txt(1110 passed), test_test_v1.txt(7063 passed), test_test_exp.txt(2386 passed), test_test_v13.txt(1020 passed) 확인
  - 근거: captures/p0_01_720p/weak_01~04.png, captures/p0_01_1080p/weak_01·03.png, captures/p0_01_crops/weak_01_720p_slots_x1.5.png 이미지 직접 확인
- 2회차: 게이트 통과 / 검수(codex) fail
  - 근거: 첨부 diff의 scripts/ui/battle_screen.gd 855행과 925행 부근에서 간단 모드의 damage·expose_damage에만 data.is_weak()로 약점 표시를 결정하고, 예측 이벤트가 비어 있는 칸은 C.C_DIM을 유지한다.
  - 근거: 첨부 diff의 tests/test_slot_weak.gd는 정화·폭풍 칼날·물의 파동·침식 붕괴의 표시와 비약점 공격·비공격·기본 방어·대기·융합 대기의 미표시를 검사한다. 손패 텍스트와 상세 모드 전환도 별도로 검사한다.
  - 근거: 첨부 diff의 scripts/dev/slice_capture.gd 154행 이후에는 화염 야수와 용암 골렘을 상대로 간단·상세 모드를 각각 캡처하는 코드가 있다.
  - 수정 지시: test_slot_weak.gd의 원본 실행 로그와 종료 코드 기록을 첨부해 통과 수, 실패 수, 오류 유무를 검증할 수 있게 하라.
  - 수정 지시: 720p와 1080p 각각에서 약점 공격이 포함된 간단·상세 모드 원본 PNG를 첨부하라. 긴 융합 문구가 표시되는 행동 칸과 인접 UI가 함께 보여야 한다.
- 3회차: 게이트 통과 / 검수(-) 중단됨
  - 롤백: 2c3c29b1 로 되돌림
- 1회차: 게이트 통과 / 검수(gemini) pass
  - 근거: scripts/ui/battle_screen.gd L858-860, L927-937: _slot_hits_weakness()가 effect in ['damage', 'expose_damage'] 및 data.is_weak()를 검사하고, _simple_slot_text()가 expose_damage에 ' 약점', 그 외 약점 공격에 ' · 약점'을 붙여 폭 206px(ui_kit.gd L96 clip_text=true) 초과를 방지함. 색상도 pe.is_empty() 시 C_DIM 우선 유지.
  - 근거: automation/runs/P0-01/attempt_1/diff.patch L1-329: 변경 파일이 captures/p0_01_{720p,1080p}/_slice_ui.txt, scripts/dev/slice_capture.gd, scripts/ui/battle_screen.gd, tests/test_p0_01.gd 5개로 한정되며 scripts/core/ 및 data/ 변경 없음.
  - 근거: automation/runs/P0-01/attempt_1/test_test_p0_01.txt L3-5 및 test_test_{runner,v1,exp,v13}.txt: 신규 143 passed/0 failed(최장 문자열 폭 201.0/206.0px, 200.0/206.0px) 및 기존 4종(1110, 7063, 2386, 1020 passed, 0 failed) 전부 통과.
  - 근거: captures/p0_01_720p 및 p0_01_1080p PNG 직접 확인: 간단 모드 약점 공격 칸만 금색 '약점' 표시, 비약점·노출·방어·융합 대기 및 손패 카드에는 미표시, 상세 모드 기존 표기 유지 확인.
- **사람 확인 필요**: 간단 모드 행동 칸의 '약점' 표시만으로 턴 계획 시 계산 피로가 실제로 줄어들고 상세 모드 없이도 충분한 직관성과 재미가 느껴지는지 확인 필요.
- **사람 확인 필요**: '약점' 문구의 금색(C_GOLD_HI)·위치·시인성이 실제 전투 화면 전체에서 눈에 잘 띄고 거슬리지 않는지 확인 필요.
- **사람 확인 필요**: 폭 제한(206px) 때문에 expose_damage('노출 8 후 피해 32 약점')만 가운데점 없이 ' 약점'을 쓰고 나머지 약점 공격 칸은 ' · 약점'을 쓰는 혼용 표기가 시각적으로 자연스러운지 확인 필요.
- 자료: `automation/runs/P0-01/`

### P0-02 시뮬 지표 확장: 카드 사용률·전략 변화율·빌드 다양성 — 검수 통과
- 1회차: 게이트 통과 / 검수(gemini) pass
  - 근거: elemental_night/captures/sim_p0_02/baseline_check.json: ok=true, expected_keys=180, matched=180, mismatch_count=0, missing_in_baseline=[], missing_in_new=[], duplicate_count=0.
  - 근거: elemental_night/captures/sim_p0_02/metrics.json (19752행) 및 metrics.csv (1726행): 15개 변형×정책 그룹 모두 checks 15종 전부 true, checks_ok=true, csv_matches_json=true, state_mutations=0, recompute_mismatch=0.
  - 근거: automation/runs/P0-02/attempt_1/test_test_{runner,v1,exp,v13,p0_01,p0_02}.txt: 6종 Godot 테스트 전부 0 failed (1110, 7063, 2386, 1020, 143, 171 passed).
  - 근거: elemental_night/tests/sim_exp.gd (1~224행) 및 tests/sim_metrics_p0_02.gd (1~194행): --metrics=1 기본 꺼짐, execute() 직전 손패·계획 기록, base_fusion_ids()를 set_experiments() 전에 확보, BattleState.copy()로 비파괴 대조 평가.
  - 근거: elemental_night/automation/tools/aggregate_sim_p0_02.py (1~651행): 표준 라이브러리만 사용, --self-test에 요구 경계 사례 7종 포함, A 회귀 불일치 시 exit 1 반환.
  - 근거: 변경 범위(git diff --stat 및 파일 확인): scripts/core/, data/experiments.json, UI·에셋, captures/sim_v13/ 변경 없음.
- **사람 확인 필요**: 구매 가치, 한 판 뒤 다시 하고 싶은지, 매 턴 고민의 재미, 성장에 따른 플레이 변화, 조합 발견의 성취감, 경쟁작 대비 선택 이유, 지루하거나 불필요한 요소 및 몰입감·조작감·타격감·소리·그림 인상은 사람 플레이로 확인 필요.
- **사람 확인 필요**: 전략 변화율의 대조 상태 규칙(enemy_hp 비율 유지, 노출·화상·저주 유지, 적별 flags 초기화)이 의도와 맞는지 확인 필요(대조 적은 원소뿐 아니라 HP·방어·패턴도 다르므로 변화 원인이 약점 단독인지 구분 불가).
- **사람 확인 필요**: 유물 조합 다양성은 자동 정책이 보상에서 항상 첫 번째 후보를 고른 결과이므로, 사람의 실제 선택 다양성과 재미는 사람 플레이로 확인 필요.
- 자료: `automation/runs/P0-02/`

### P0-03 카드 12종·융합 6종 감사 보고서 — 검수 통과
- 1회차: 게이트 통과 / 검수(gemini) pass
  - 근거: C:/민규앱/123/elemental_night/captures/sim_p0_03/baseline_check.json(1~42, 1299~1303줄): A 회귀 대조 ok=true, matched=180/180, mismatch_count=0, other_field_diffs_info.count=180(전부 p0_03 필드만 차이).
  - 근거: C:/민규앱/123/elemental_night/captures/sim_p0_03/audit.json(4757~4883줄): 9개 그룹 검산 15항목 및 turn_cmp_checks 9건 전부 true, checks_ok=true.
  - 근거: C:/민규앱/123/elemental_night/docs/BALANCE_AUDIT.md(168~263, 570~576, 722~734, 738~802, 902~991줄) 및 captures/sim_p0_03/audit_tables.md: A greedy erosion 52/373(13.9%), survival erosion 45/591(7.6%), fire_wind 0/315·0/485, wind_fire->fire_wind 뒤집기 greedy 144쌍(열등 112, 같음 32, 상충/우세 0); F_roles greedy fire_wind 103/312(33.0%), 승률 57/60; G_card_roles greedy erosion 120/374(32.1%), survival 승률 50/60.
  - 근거: C:/민규앱/123/elemental_night/data/experiments.json(3~11, 73~87줄) 및 scripts/core/game_data.gd(39, 97~145줄): default.card_roles=false, default.fusion_roles=false, set_experiments()가 _base_cards/_base_fusions/_base_relics 복원 후 패치 및 인덱스 재구성.
  - 근거: C:/민규앱/123/elemental_night/tests/test_exp.gd(85~530줄) 및 captures/sim_p0_03/logs/test_{runner,v1,exp,v13,p0_02,p0_03}.log: 기존 e01~e08 유지, e09_card_roles·e10_fusion_roles_restore 추가 후 test_exp 2505/0, test_runner 1110/0, test_v1 7063/0, test_v13 1020/0, test_p0_02 171/0, test_p0_03 32/0 통과.
- **사람 확인 필요**: 현행(A)과 두 후보(fusion_roles, card_roles)를 같은 시드로 직접 플레이해 매 턴 선택이 고민할 만한지(화+풍의 '피해 50' 대 '피해 44 + 적 공격 -8', 침식 '노출 6 + 피해 12'의 준비 카드 성격과 표식과의 구분), 조합 발견 성취감, 성장에 따른 전략 변화, 반복·지루함 감소 여부를 확인한다.
- **사람 확인 필요**: 몰입감, 조작감, 타격감, 소리와 그림의 인상, 구매 가치, 재플레이 의향, 경쟁작 대비 선택 이유를 직접 플레이로 판단한다(자동 정책 수치는 재미 판단을 대신하지 않음).
- **사람 확인 필요**: 이번 작업은 헤드리스 시뮬·테스트만 실행했으므로, 실험을 켠 실제 전투 화면에서 카드·융합 문구 가독성과 렌더링·프레임 체감을 확인하고 기본 채택 여부를 결정한다.
- 자료: `automation/runs/P0-03/`

### P0-04 유물 실험 재설계: 교체가 아닌 추가 방식 — 검수 통과
- 1회차: 게이트 통과 / 검수(claude) pass
  - 근거: 원자료 직접 대조: A·D_relics 360판이 captures/sim_v13과 공통 필드 28개에서 불일치 0건, 타임아웃 0/540
  - 근거: 재집계 산출물 4개가 captures/sim_p0_04 저장본과 바이트 동일, 집계 종료 코드 0, 집계기 --self-test 63 통과
  - 근거: 추가형 재실행 표본 74판(simple 60, survival 6, greedy 8)이 저장 원자료와 일치 — 지어낸 수치 아님
  - 근거: 기본 규칙 데이터 변경 없음: 변경된 추적 파일은 10개(experiments.json, game_data.gd, battle_engine.gd, main.gd, battle_screen.gd, sim_exp.gd, test_exp.gd, test_v13.gd, 집계기, DEV_REPORT.md)와 captures/sim_p0_04 신규 파일뿐. relics/cards/fusions.json과 기존 captures는 diff 없음
  - 근거: battle_engine.gd: 성장 훅 6곳이 growth(교체형 또는 추가형) 조건으로 묶였고, 추가형에서만 aux_relics가 붙는다. 원자료에서 A와 D_relics의 aux_triggers는 모두 비어 있음
  - 근거: DEV_REPORT.md 10절: 실행·집계 명령, 정책별 비교표, 동일 시드 전환 건수(시드 번호 포함), 테스트 결과가 있고, 가설은 '지지되지 않음, 가설로만 기록'으로 적었으며 단일 턴 검증과 7층 회차 결과를 구분함. 삭제된 줄 0
- **사람 확인 필요**: 실제 플레이에서 추가형 유물의 구매 가치, 한 판 뒤 다시 하고 싶은지, 유물 획득 후 순서·융합을 고민하는 재미, 조합 발견의 성취감, 불필요한 계산 증가 여부, 몰입감·조작감 — 자동 테스트로는 판단하지 않음
- **사람 확인 필요**: 화면 확인 안 됨: 추가형 유물 설명(원래 설명 + '추가: …', 구현 담당 보고로는 최대 71자, 기존 최대 45자)이 보상 카드·툴팁에서 잘리는지 실행→캡처→확인 필요. battle_screen.gd의 aux_relics 발동 표시와 main.gd의 --exp=growth_relics_add 토큰도 화면 동작 미확인
- **사람 확인 필요**: 프레임 시간 측정값 없음
- **사람 확인 필요**: 결정 필요: 추가형에서 달의 목걸이를 보상 풀에 넣은 것(교체형과 같은 풀)은 구현 담당의 판단이다. 이 때문에 A 대비 차이에는 유물 효과와 보상 추첨 변화가 섞여 있다. 유지할지, 풀에서 뺀 대조 실험을 추가로 돌릴지 결정 필요
- **사람 확인 필요**: survival 승률 A 45/60, 교체형 41/60, 추가형 42/60의 차이는 60판 표본에서 통계 검정 없이 기록된 값이다. '기존 효과 소실이 원인'이라는 가설은 이번 자료로 지지되지 않았다
- 자료: `automation/runs/P0-04/`

### P0-05 fusion_roles 200시드 확대 검증 — 검수 통과
- 1회차: 게이트 통과 / 검수(claude) pass
  - 근거: tests/sim_exp.gd diff: VARIANTS 에 F_roles_6_4 추가, DEF_OVERRIDES 는 fire_wind 의 attack_reduce 6 / attack_reduce_boss 4 만 덮어씀. make_data() 가 변형마다 GameData.new() 를 만들고, 덮어쓸 자리 없음·set_experiments 거부·실효 값 불일치 시 null 을 돌려 quit(1).
  - 근거: 기존 테스트 파일은 수정·삭제되지 않음(신규는 tests/test_p0_05.gd, tests/sim_opp_p0_05.gd, automation/tools/report_p0_05.py). data/ 와 scripts/ 변경 없음.
  - 근거: 원자료 재집계가 보고서 표 1·2·3 및 RESULT.json 의 수치와 모두 일치해 지어낸 수치는 발견되지 않음.
  - 근거: 지시서와 다른 점: 9개 시뮬을 PowerShell 순차 반복문이 아니라 Git Bash 에서 동시에 실행했다(DEV_REPORT 11.3 과 RESULT.json not_verified 에 명시). 인자는 같고 A·F_roles 의 시드 0~59 가 기준 원자료와 일치하므로 결과에 영향이 없다고 판단.
  - 근거: 결론은 판단 보류·기본값 유지로, 정책별 결과가 엇갈리면 보류하라는 지시서 조건에 맞음. 프레임 시간과 화면은 11.7 에 확인 안 됨으로 기록.
  - 근거: 검수 범위 한계: 시뮬과 테스트를 직접 재실행하지는 않았고(파일 수정 금지), 기존 원자료·로그·관리자 테스트 결과로 확인했다. 동시 기회는 fuse_opportunities() 를 실행하지 않고 손패 구성 규칙으로 재계산했으며 전 칸이 일치했다.
- **사람 확인 필요**: 같은 시드에서 8/6 과 6/4 를 직접 플레이해 화염 폭풍의 공격 감소를 체감하는지, 집중 화염과 고민해서 고르는지, 상황과 성장에 따라 선택이 달라지는지 확인 필요.
- **사람 확인 필요**: 조합 발견의 성취감, 반복 계산의 피로, 몰입·조작감·타격감·소리·그림의 인상은 사람 확인 필요.
- **사람 확인 필요**: 돈을 내고 살 가치, 한 판 뒤 다시 하고 싶은지, 경쟁작 대신 고를 이유는 사람 확인 필요.
- **사람 확인 필요**: 실제 게임 화면·이미지와 프레임 시간은 이번 헤드리스 실행과 검수에서 확인 안 됨.
- **사람 확인 필요**: 승패 차이는 200판 중 0~5판이며 통계 검정이 없다. 8/6 대 6/4 최종 채택 여부와, 보스 감소량만 바꾼 후속 실험(8/4, 6/6 등)을 할지는 사람이 결정해야 한다.
- 자료: `automation/runs/P0-05/`

### P0-06 보상 실험 검증: 사람처럼 고르는 정책 추가 — 검수 통과
- 1회차: 게이트 통과 / 검수(claude) invalid
  - 수정 지시: 검수 응답에서 판정 JSON을 찾지 못함
- 2회차: 게이트 통과 / 검수(claude) pass
  - 근거: 변경 범위: git status 115개 전부 추가(A) 또는 수정(M)이며 captures/sim_p0_06/ 밖은 automation/tools/aggregate_sim_p0_06.py, docs/DEV_REPORT.md, tests/sim_exp.gd, tests/sim_reward_p0_06.gd, tests/test_p0_06.gd 5개뿐. data/·scripts/·captures/sim_v13/ 변경 없음.
  - 근거: tests/sim_exp.gd diff: --reward-policy 생략 시 파일명·필드가 그대로이고(reward_explicit 일 때만 p0_06·reward_policy 추가), 알 수 없는 값은 quit(1). 직접 실행한 --reward-policy=bogus 는 'unknown reward policy: bogus' 출력 후 exit 1.
  - 근거: 적용 범위: _take_reward() 는 phase 가 'reward' 일 때만 정책을 쓰고 start_relic·treasure 는 0번 칸 유지, 기존 take_reward_relic() 경로 사용, 실패는 errors 에만 기록. 원자료에서 정책 미적용 화면은 전부 slot 0 임을 확인. 보고서 12.2 에 단계별 범위 표 기록.
  - 근거: 표본 재실행: Godot 4.7.2 콘솔로 D_rewards/greedy/random 시드 0~3 을 임시 폴더에 돌려 저장 원자료와 비교, 4판 모두 ms 제외 전 필드 동일. 임시 폴더는 삭제했고 git status 는 115줄 그대로.
  - 근거: 보고서 12장은 자동 정책 집계가 재미·사람 선택의 근거가 아니라고 명시하고(623줄), 원인 설명 2건을 '추측'으로 구분했으며(630~631줄) 화면은 '확인 안 됨'으로 기록(802줄).
  - 근거: 검수 한계: 18조합 1,080회차 전체와 회귀 3개 시뮬은 다시 돌리지 않았고(4시드 표본만 재실행), 기존 테스트 4종은 관리자 실행 결과를 사용했다.
- **사람 확인 필요**: 보상 선택이 매 턴의 고민과 이후 전투 방식에 영향을 주는지, 성장에 따라 플레이가 달라지는지, 조합 발견의 성취감이 있는지 A 와 D_rewards 를 직접 플레이해 판단.
- **사람 확인 필요**: 보상 선택 흐름의 조작 편의·몰입, 반복 계산이나 불필요한 선택 여부, 구매 가치, 재도전 의향, 경쟁작 대신 고를 이유.
- **사람 확인 필요**: 보상 화면·영상은 헤드리스 실행이라 확인 안 됨. 화면 상태는 사람이 직접 봐야 한다.
- **사람 확인 필요**: 참고(판정 아님): 회차당 전투 보상 화면이 1.27~1.55개뿐이고 build_fit 이 85~100% 첫 칸을 골라 first 와 거의 같다. 이 자동 시뮬로는 A 와 D_rewards 가 거의 구분되지 않으므로, 이 비교 설계를 유지할지는 사람이 결정해야 한다.
- 자료: `automation/runs/P0-06/`

### P1-01 명중 타이밍 점검 도구 — 검수 통과
- 1회차: 게이트 통과 / 검수(claude) pass
  - 근거: git diff --cached --name-only에서 captures/slice/timing 밖의 변경은 docs/DEV_REPORT.md, scripts/dev/slice_capture.gd, scripts/fx/spell_fx.gd, scripts/ui/battle_screen.gd, tests/test_p1_01.gd 다섯 개뿐. data/*.json, BattleEngine, RunState, 기존 테스트는 변경 없음.
  - 근거: 캡처 PNG 4장을 직접 열어 확인. 수정 전: shot_before_wave_01_b_vfx.png는 첫 물결이 골렘에 닿았는데 300 / 300·숫자 없음, shot_before_wave_02_b_number+hp.png는 -10과 290 / 300이 뜰 때 물결이 이미 지나간 상태. 수정 후: shot_after_wave_01_b_vfx.png는 접촉 프레임에 300 / 300, shot_after_wave_02_b_number+hp.png는 물결 세 겹이 아직 화면에 있는 상태에서 -10과 290 / 300.
  - 근거: run_before.log는 wave가 f28→f35(7프레임), run_after.log는 f28→f29(1프레임). 나머지 17종의 간격은 전후 모두 최대 약 0.052초(water_earth)로 유지.
  - 근거: slice_capture.gd의 _tm_probe는 action·vfx·on_impact·number·hp를 같은 콜백에서 Time.get_ticks_usec와 Engine.get_process_frames로 찍음. on_impact는 VFX 기준점과 별도 기록(gap_on_impact_minus_vfx_us, 예: 수정 전 wave 114835us). 대상·종류 불일치, 타임아웃, headless 실행은 오류로 처리하고 종료 코드 1.
  - 근거: HP 계측은 battle_screen._set_bar에서 라벨 문자열이 바뀐 순간에 찍고, hp_before/hp_after를 엔진 결과와 대조함(예: wave는 적 300→290, heal은 아군 70→86). 잔상 바 보간이나 RunState 내부 시각은 쓰지 않음.
  - 근거: 연출 경로는 blade만 generic(_staged_generic), 나머지 17종 bespoke, fallback 0종으로 JSON의 vfx_path에 기록됨.
- **사람 확인 필요**: 기준점 선택은 구현 담당의 판단임('피해·회복을 전달하는 박자'). flare·heal·purify·fire_wind·fire_fire·earth_light 등은 기준점이 명중 콜백 직후의 폭발·버스트 시작이라 간격이 구조적으로 0에 가깝다. 선행 박자를 기준으로 하면 fire_wind(회오리 시작→숫자 +0.536초), heal(빛기둥 +0.551초), water_earth(물 스밈 +0.547초), earth_light(암석 +0.483초), rock(+0.117초)이 0.1초를 넘는다(outliers.json의 reference_only_pre_beats_over_threshold). 지시서의 '지속 연출은 최초 발동을 잰다'를 fire_wind 회오리에 적용할지는 사람이 화면을 보고 정해야 한다.
- **사람 확인 필요**: 고친 wave가 실제 플레이에서 명중과 숫자·HP 반응이 한 타격으로 읽히는지. 수정 후에는 첫 물결 접촉 직후 숫자가 뜨고 뒤 물결 두 겹이 그 뒤에 도착한다.
- **사람 확인 필요**: wave 외 17종은 화면 캡처가 없어 표의 숫자만 있음(화면 확인 안 됨). 2x, 낮은 품질, 다른 해상도·주사율에서의 간격도 확인 안 됨.
- **사람 확인 필요**: 전후 표는 각 1회 실행 값이다. '수정 전 3회 모두 7프레임' 주장은 저장소에 로그가 2건(run_before.log, _slice_timing_shots_before.txt)뿐이라 3회째는 확인 안 됨.
- **사람 확인 필요**: equiv는 검수자가 재실행하지 않았다. 독립 재실행이 필요하면 DEV_REPORT 13.2절 ④ 명령을 쓴다.
- **사람 확인 필요**: 타격감·소리·몰입·조작감, 구매 가치, 재플레이 의향, 매 턴 고민의 재미, 성장 체감, 조합 발견의 성취감, 경쟁작 대신 고를 이유, 지루하거나 불필요한 요소는 이번 표와 테스트로 판정하지 않는다.
- 자료: `automation/runs/P1-01/`

## 다음 작업
- P1-02 몬스터별 공략 실험: 망자의 기사 기믹 (P1)
- P1-R1 Steam 경쟁작 조사 (성공·실패 요인, 리뷰, 매출 추정) (P1)

## 이 보고서의 한계
- 여기의 '검수 통과'는 AI 검수자와 자동 테스트 기준이다. 재미·몰입감·조작감·그래픽 인상은 사람이 플레이해야 확인된다.
- 실패·롤백 내역은 위 작업별 기록과 `automation/logs/` 에 있다.
