{
  "verdict": "pass",
  "criteria": [
    {
      "item": "P0-02 선행 검증",
      "ok": true,
      "evidence": "captures/sim_p0_03/logs/p0_02_selftest.log(SELF-TEST: 43 passed, 0 failed, exit=0), captures/sim_p0_03/logs/test_p0_02.log 및 관리자 결과(171 passed, 0 failed, exit=0), captures/sim_p0_03/baseline_check.json(ok=true, expected_keys=180, matched=180, mismatch_count=0, missing=0, duplicate_count=0, other_field_diffs_info.count=180 전체 fields=[\"p0_03\"]) 및 p0_02_recheck/baseline_check.json(ok=true, matched=180, other_field_diffs_info.count=0) 확인."
    },
    {
      "item": "감사표의 완전성과 재현성",
      "ok": true,
      "evidence": "docs/BALANCE_AUDIT.md 1~8절에 원자료 경로, 명령, 반올림·분모 0 규칙, 임계값, deal_pool(12종)·DEAL_EXCLUDED_EFFECTS=[\"cleanse\"] 대조, 카드 12종·융합 6종 정책별 수치, BattleState.copy() 범위 및 AutoPlayer.best_plan() 한계를 기록함. captures/sim_p0_03/logs/audit_selftest.log(16 passed, 0 failed, exit=0), test_p0_03.log(32 passed, 0 failed, exit=0), captures/sim_p0_03/audit.json(checks_ok=true, turn_cmp_checks 9건 전부 replay_ok/state_unchanged/copy_scope_ok/no_illegal=true), audit.csv(892줄, 분모 0 빈칸), audit_tables.md 및 turn_cmp/A__greedy__rules_A.examples.jsonl 수치가 문서 AUTO 구간 및 본문과 일치함."
    },
    {
      "item": "동일 시드 비교",
      "ok": true,
      "evidence": "captures/sim_p0_03/raw/{A,F_roles,G_card_roles}__{simple,greedy,survival}__0_60.meta.json 9개에서 A는 전체 꺼짐(false/\"\"), F_roles는 fusion_roles만 true, G_card_roles는 card_roles만 true임을 확인. 회차 JSONL 각 60행(seed 0~59)과 audit.json의 seeds_exactly_0_59=true, no_duplicate_seeds=true 확인. docs/BALANCE_AUDIT.md 10.1~10.5절의 회차 비교표·단일 턴 비교표 수치가 captures/sim_p0_03/audit.json 및 turn_cmp/A__greedy__rules_{A,F_roles,G_card_roles}.json과 일치함."
    },
    {
      "item": "실험 기본값과 복원",
      "ok": true,
      "evidence": "data/experiments.json(3~11줄 default.card_roles=false, default.fusion_roles=false) 및 scripts/core/game_data.gd(39줄 exp.card_roles=false, 108~145줄 set_experiments 기본 복원 후 패치 및 _index_cards/fusion_by_pair/relic_by_id 재구성) 확인. 구현 후보는 fusion_roles(재사용)와 card_roles(신규) 2개이며 data/cards.json·data/fusions.json 기본값은 변경 없음. tests/test_exp.gd(391~530줄 e09_card_roles, e10_fusion_roles_restore)가 기본 꺼짐·효과·반복 적용·set_experiments({}) 복원(새 인스턴스와 스냅샷·battle_trace 일치)을 검증하며 test_exp.log 2505 passed, 0 failed, exit=0."
    },
    {
      "item": "기존 테스트 4종",
      "ok": true,
      "evidence": "관리자 테스트 결과 및 captures/sim_p0_03/logs/test_{runner,v1,exp,v13}.log에서 모두 exit=0·실패/오류 0 확인: test_runner(1110/0), test_v1(7063/0), test_exp(2505/0), test_v13(1020/0)."
    }
  ],
  "evidence": [
    "C:/민규앱/123/elemental_night/captures/sim_p0_03/baseline_check.json(1~42, 1299~1303줄): A 회귀 대조 ok=true, matched=180/180, mismatch_count=0, other_field_diffs_info.count=180(전부 p0_03 필드만 차이).",
    "C:/민규앱/123/elemental_night/captures/sim_p0_03/audit.json(4757~4883줄): 9개 그룹 검산 15항목 및 turn_cmp_checks 9건 전부 true, checks_ok=true.",
    "C:/민규앱/123/elemental_night/docs/BALANCE_AUDIT.md(168~263, 570~576, 722~734, 738~802, 902~991줄) 및 captures/sim_p0_03/audit_tables.md: A greedy erosion 52/373(13.9%), survival erosion 45/591(7.6%), fire_wind 0/315·0/485, wind_fire->fire_wind 뒤집기 greedy 144쌍(열등 112, 같음 32, 상충/우세 0); F_roles greedy fire_wind 103/312(33.0%), 승률 57/60; G_card_roles greedy erosion 120/374(32.1%), survival 승률 50/60.",
    "C:/민규앱/123/elemental_night/data/experiments.json(3~11, 73~87줄) 및 scripts/core/game_data.gd(39, 97~145줄): default.card_roles=false, default.fusion_roles=false, set_experiments()가 _base_cards/_base_fusions/_base_relics 복원 후 패치 및 인덱스 재구성.",
    "C:/민규앱/123/elemental_night/tests/test_exp.gd(85~530줄) 및 captures/sim_p0_03/logs/test_{runner,v1,exp,v13,p0_02,p0_03}.log: 기존 e01~e08 유지, e09_card_roles·e10_fusion_roles_restore 추가 후 test_exp 2505/0, test_runner 1110/0, test_v1 7063/0, test_v13 1020/0, test_p0_02 171/0, test_p0_03 32/0 통과."
  ],
  "fixes": [],
  "needs_human": [
    "현행(A)과 두 후보(fusion_roles, card_roles)를 같은 시드로 직접 플레이해 매 턴 선택이 고민할 만한지(화+풍의 '피해 50' 대 '피해 44 + 적 공격 -8', 침식 '노출 6 + 피해 12'의 준비 카드 성격과 표식과의 구분), 조합 발견 성취감, 성장에 따른 전략 변화, 반복·지루함 감소 여부를 확인한다.",
    "몰입감, 조작감, 타격감, 소리와 그림의 인상, 구매 가치, 재플레이 의향, 경쟁작 대비 선택 이유를 직접 플레이로 판단한다(자동 정책 수치는 재미 판단을 대신하지 않음).",
    "이번 작업은 헤드리스 시뮬·테스트만 실행했으므로, 실험을 켠 실제 전투 화면에서 카드·융합 문구 가독성과 렌더링·프레임 체감을 확인하고 기본 채택 여부를 결정한다."
  ]
}
