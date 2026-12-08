#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""P0-03 밸런스 감사 집계 (Python 표준 라이브러리만 사용).

입력  : tests/sim_exp.gd 를 --metrics=1 --audit=1 로 돌린 폴더 (--input, 기본 captures/sim_p0_03/raw)
        tests/audit_turn_p0_03.gd 가 만든 고정 상태 단일 턴 비교 (--turn-cmp, 기본 captures/sim_p0_03/turn_cmp)
        P0-02 집계기의 A 회귀 대조 결과 (--out 폴더의 baseline_check.json, 있으면 읽기만 한다)
출력  : --out 폴더에 audit.json, audit.csv, audit_tables.md
        --write-doc : docs/BALANCE_AUDIT.md 의 <!-- AUTO:이름 --> … <!-- /AUTO:이름 --> 구간을 audit_tables.md 와 같은 내용으로 교체
        --check-doc : 문서의 AUTO 구간이 이번에 다시 만든 표와 글자 단위로 같은지 확인 (다르면 종료 코드 1)

정의 (P0-02 의 분자·분모를 그대로 쓴다. 비율은 변형×정책별 정수 합을 먼저 내고 나눈다):
  카드  dealt        = 제출 직전 최종 손패에 그 id 가 나온 장수 (P0-02 card_usage 분모)
        picked       = 제출 계획 CARD 슬롯에 들어간 장수 (P0-02 card_usage 분자) = picked_ind + picked_mat
        picked_ind   = 융합되지 않은 슬롯(개별 사용), picked_mat = 융합 재료 슬롯
        exec_ind/mat = 실제 발동한 장수 (전투가 먼저 끝나 실행되지 않은 슬롯 제외)
  융합  opp_turns    = 손패로 그 레시피가 합법(TurnPlan.can_fuse)이었던 제출 턴 수
        plan_turns   = 제출 계획에 그 레시피가 1개 이상 있던 턴 수, submitted = 제출 횟수 (P0-02 fusion_share 분자)
        share        = submitted / 전체 제출 융합 수 (P0-02 fusion_share), executed = 실제 발동 횟수
분모 0 인 비율: JSON null, CSV 빈칸, 표 '해당 없음'.

자동 정책의 선택을 센 값이다. 사람의 선택이나 재미의 근거가 아니다.
종료 코드: 0 = 정상, 1 = 검산 실패 또는 문서 불일치, 2 = 입력 없음.
"""
import argparse
import csv
import io
import json
import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import aggregate_sim_p0_02 as p02  # noqa: E402  (P0-02 정의 재사용)

POLICIES = ["simple", "greedy", "survival"]
SEARCH_POLICIES = ["greedy", "survival"]
BASE_VARIANT = "A"
CANDIDATES = {"F_roles": "fusion_roles", "G_card_roles": "card_roles"}
VARIANTS = [BASE_VARIANT] + list(CANDIDATES)
EXPECTED_SEEDS = list(range(0, 60))
CLASSES = ["dominated", "equal", "tradeoff", "dominates"]
NA = "해당 없음"

# 판정 임계값 (문서 2절에 같은 값이 적혀 있다)
LOW_CARD_RATE = 0.20       # 카드 선택률(picked/dealt) 미만이면 저선택
LOW_CARD_MIN_DEALT = 100   # 최소 배분 기회
HIGH_CARD_RATE = 0.85      # 카드 선택률 이상이면 선택 집중
LOW_FUSION_RATE = 0.10     # 융합 기회 대비 선택률(plan_turns/opp_turns) 미만이면 저선택
LOW_FUSION_MIN_OPP = 50    # 최소 합법 기회 턴
HIGH_FUSION_SHARE = 0.30   # 전체 제출 융합 중 점유율 이상이면 선택 집중 (6종 균등 = 0.167)
HIGH_FUSION_MIN_TOTAL = 100

CSV_COLUMNS = ["variant", "policy", "metric", "key", "numerator", "denominator", "rate", "note"]


def rate(num, den):
    return p02.rate(num, den)


def pct(num, den):
    """표 표기: 백분율 소수 첫째 자리 (정수 분자·분모에서 직접 계산). 분모 0 이면 '해당 없음'."""
    if num is None or den is None or not den:
        return NA
    return "%.1f%%" % (100.0 * num / den)


def frac(num, den):
    return "%d/%d (%s)" % (num, den, pct(num, den))


def mean1(num, den):
    return NA if not den else "%.2f" % (num / den)


# ---------------------------------------------------------------- 그룹 집계

def audit_group(variant, policy, g):
    meta, rows, turns = g["meta"], g["rows"], g["turns"] or []
    card_ids = list(meta.get("card_ids") or [])
    base_fusions = list(meta.get("base_fusion_ids") or [])
    deal_pool = list(meta.get("deal_pool") or [])
    excluded = list(meta.get("deal_excluded_effects") or [])
    card_info = meta.get("card_info") or {}
    pairs = meta.get("fusion_pairs") or {}
    cards = {c: {"dealt": 0, "picked": 0, "picked_ind": 0, "picked_mat": 0, "exec_ind": 0, "exec_mat": 0} for c in card_ids}
    fus = {f: {"opp_turns": 0, "plan_turns": 0, "submitted": 0, "executed": 0} for f in base_fusions}
    tot = {"turns": 0, "fusion_total": 0, "turns_with_fusion": 0, "guard_slots": 0, "empty_slots": 0,
           "exec_guard": 0, "turns_without_audit": 0, "plan_not_in_opp": 0}

    def card(cid):
        return cards.setdefault(cid, {"dealt": 0, "picked": 0, "picked_ind": 0, "picked_mat": 0, "exec_ind": 0, "exec_mat": 0})

    def fusion(fid):
        return fus.setdefault(fid, {"opp_turns": 0, "plan_turns": 0, "submitted": 0, "executed": 0})

    for t in turns:
        tot["turns"] += 1
        if "fuse_opp" not in t or "exec" not in t:
            tot["turns_without_audit"] += 1
            continue
        for cid in t["hand"]:
            card(cid)["dealt"] += 1
        plan = t["plan"]
        mat_slots = set()
        for f in plan["f"]:
            mat_slots.add(int(f[0]))
            mat_slots.add(int(f[0]) + 1)
        for i, s in enumerate(plan["s"]):
            if s[0] == "c":
                card(s[2])["picked"] += 1
                card(s[2])["picked_mat" if i in mat_slots else "picked_ind"] += 1
            elif s[0] == "g":
                tot["guard_slots"] += 1
            else:
                tot["empty_slots"] += 1
        for fid in t["fuse_opp"]:
            fusion(fid)["opp_turns"] += 1
        in_plan = set()
        for f in plan["f"]:
            fusion(f[1])["submitted"] += 1
            tot["fusion_total"] += 1
            in_plan.add(f[1])
        for fid in in_plan:
            fusion(fid)["plan_turns"] += 1
            if fid not in t["fuse_opp"]:
                tot["plan_not_in_opp"] += 1
        if plan["f"]:
            tot["turns_with_fusion"] += 1
        for e in t["exec"]:
            slot, kind, eid = int(e[0]), e[1], e[2]
            if kind == "card":
                card(eid)["exec_ind"] += 1
            elif kind == "fusion":
                fusion(eid)["executed"] += 1
                for k in (slot - 1, slot):
                    card(plan["s"][k][2])["exec_mat"] += 1
            elif kind == "guard":
                tot["exec_guard"] += 1

    for cid, c in cards.items():
        info = card_info.get(cid, {})
        c["element"] = info.get("element", "")
        c["effect"] = info.get("effect", "")
        c["in_deal_pool"] = cid in deal_pool
        c["excluded_by_effect"] = info.get("effect", "") in excluded
        if c["excluded_by_effect"] or not c["in_deal_pool"]:
            c["deal_status"] = "배분 제외"
        elif c["dealt"] == 0:
            c["deal_status"] = "배분 풀에 있으나 표본 0회"
        else:
            c["deal_status"] = "배분됨"
        flags = []
        if c["dealt"] < LOW_CARD_MIN_DEALT:
            flags.append("표본 부족")
        else:
            r = c["picked"] / c["dealt"]
            if r < LOW_CARD_RATE:
                flags.append("저선택")
            if r >= HIGH_CARD_RATE:
                flags.append("집중")
        c["flags"] = flags
    for fid, f in fus.items():
        pr = pairs.get(fid, {})
        f["a"], f["b"] = pr.get("a", ""), pr.get("b", "")
        f["kind"] = "base" if fid in base_fusions else "experiment"
        f["fusion_total"] = tot["fusion_total"]
        flags = []
        if f["opp_turns"] < LOW_FUSION_MIN_OPP:
            flags.append("표본 부족")
        elif f["plan_turns"] / f["opp_turns"] < LOW_FUSION_RATE:
            flags.append("저선택")
        if tot["fusion_total"] >= HIGH_FUSION_MIN_TOTAL and f["submitted"] / tot["fusion_total"] >= HIGH_FUSION_SHARE:
            flags.append("집중")
        f["flags"] = flags

    # 회차 결과·보상
    wins = sum(1 for r in rows if r.get("outcome") == "victory")
    turn_sum = sum(int(r.get("turns", 0)) for r in rows)
    rs = p02.relic_stats(rows)
    offered, taken, screens = {}, {}, 0
    for r in rows:
        a = r.get("p0_03") or {}
        screens += int(a.get("reward_screens", 0))
        for k, n in (a.get("reward_offered") or {}).items():
            offered[k] = offered.get(k, 0) + int(n)
        for k, n in (a.get("reward_taken") or {}).items():
            taken[k] = taken.get(k, 0) + int(n)
    c02, has_strategy, _reasons, extra = p02.sum_run_counters(rows, card_ids)
    seeds = sorted(int(r["seed"]) for r in rows)
    exec_fusions = {}
    exec_cards = {}
    for r in rows:
        for k, n in (r.get("fusions") or {}).items():
            exec_fusions[k] = exec_fusions.get(k, 0) + int(n)
        for k, n in (r.get("cards") or {}).items():
            exec_cards[k] = exec_cards.get(k, 0) + int(n)
    exp = meta.get("experiments") or {}
    on_keys = sorted(k for k, v in exp.items() if v not in (False, "", None))
    want_on = [] if variant == BASE_VARIANT else [CANDIDATES.get(variant, "?")]
    checks = {
        "seeds_exactly_0_59": seeds == EXPECTED_SEEDS,
        "no_duplicate_seeds": not g["dups"] and len(seeds) == len(set(seeds)),
        "experiments_as_expected": on_keys == want_on,
        "card_ids_12": len(card_ids) == 12 and len(set(card_ids)) == 12 and all(c in cards for c in card_ids) and len(cards) == 12,
        "base_fusions_6": len(base_fusions) == 6 and len(set(base_fusions)) == 6 and all(f in fus for f in base_fusions),
        "all_turns_have_audit_fields": tot["turns_without_audit"] == 0,
        "turns_eq_run_turns": tot["turns"] == turn_sum,
        "card_counts_match_p0_02": all(cards[c]["dealt"] == c02["hand_seen"].get(c, 0) and cards[c]["picked"] == c02["plan_cards"].get(c, 0) for c in cards),
        "picked_eq_ind_plus_mat": all(c["picked"] == c["picked_ind"] + c["picked_mat"] for c in cards.values()),
        "fusion_counts_match_p0_02": all(fus[f]["submitted"] == c02["fusion_recipes"].get(f, 0) for f in fus) and tot["fusion_total"] == c02["fusion_total"],
        "submitted_fusions_were_legal_opportunities": tot["plan_not_in_opp"] == 0 and all(f["plan_turns"] <= f["opp_turns"] for f in fus.values()),
        "executed_le_submitted": all(f["executed"] <= f["submitted"] for f in fus.values()) and all(c["exec_ind"] <= c["picked_ind"] and c["exec_mat"] <= c["picked_mat"] for c in cards.values()),
        "executed_match_run_rows": all(fus[f]["executed"] == exec_fusions.get(f, 0) for f in fus) and all(cards[c]["exec_ind"] == exec_cards.get(c, 0) for c in cards),
        "reward_taken_le_offered": all(taken.get(k, 0) <= offered.get(k, 0) for k in taken) and sum(taken.values()) == screens,
        "no_state_mutation": extra["state_mutations"] == 0,
    }
    return {
        "variant": variant, "policy": policy, "runs": len(rows), "seeds": [seeds[0], seeds[-1]] if seeds else [],
        "experiments": exp, "experiments_on": on_keys, "deal_pool": deal_pool, "deal_excluded_effects": excluded,
        "card_ids": card_ids, "base_fusion_ids": base_fusions, "cards": cards, "fusions": fus, "totals": tot,
        "run": {"wins": wins, "runs": len(rows), "turn_sum": turn_sum,
                "strategy": {"changed": c02["changed"], "valid": c02["valid"]} if has_strategy else None,
                "relic_distinct": len(rs["combos"]), "relic_complete": rs["complete"],
                "outcomes": {r["seed"]: r.get("outcome") for r in rows}, "turns_by_seed": {r["seed"]: int(r.get("turns", 0)) for r in rows}},
        "rewards": {"screens": screens, "offered": offered, "taken": taken},
        "checks": checks,
    }


def paired(a, b):
    """같은 정책·같은 시드 짝 비교 (a = 현행, b = 후보)."""
    ao, bo = a["run"]["outcomes"], b["run"]["outcomes"]
    at, bt = a["run"]["turns_by_seed"], b["run"]["turns_by_seed"]
    common = sorted(set(ao) & set(bo))
    return {"common_seeds": len(common),
            "loss_to_win": sum(1 for s in common if ao[s] != "victory" and bo[s] == "victory"),
            "win_to_loss": sum(1 for s in common if ao[s] == "victory" and bo[s] != "victory"),
            "outcome_changed": sum(1 for s in common if ao[s] != bo[s]),
            "turns_changed": sum(1 for s in common if at[s] != bt[s]),
            "turn_diff_sum": sum(bt[s] - at[s] for s in common)}


# ---------------------------------------------------------------- CSV

def csv_rows(groups):
    out = []

    def add(g, metric, key, num, den, note=""):
        out.append({"variant": g["variant"], "policy": g["policy"], "metric": metric, "key": key,
                    "numerator": num, "denominator": den, "rate": rate(num, den) if num is not None else None, "note": note})

    for g in groups:
        for cid in g["card_ids"]:
            c = g["cards"][cid]
            note = ";".join([c["deal_status"]] + c["flags"])
            add(g, "card_pick", cid, c["picked"], c["dealt"], note)
            add(g, "card_pick_individual", cid, c["picked_ind"], c["dealt"])
            add(g, "card_pick_material", cid, c["picked_mat"], c["dealt"])
            add(g, "card_executed", cid, c["exec_ind"] + c["exec_mat"], c["picked"])
        for fid, f in g["fusions"].items():
            note = ";".join(["%s>%s" % (f["a"], f["b"]), f["kind"]] + f["flags"])
            add(g, "fusion_opp_pick", fid, f["plan_turns"], f["opp_turns"], note)
            add(g, "fusion_share", fid, f["submitted"], g["totals"]["fusion_total"])
            add(g, "fusion_executed", fid, f["executed"], f["submitted"])
        r = g["run"]
        add(g, "win_rate", "wins", r["wins"], r["runs"])
        add(g, "battle_turns", "turn_sum_per_run", r["turn_sum"], r["runs"], "mean_not_rate")
        out[-1]["rate"] = None
        add(g, "fusion_turn_share", "turns_with_fusion", g["totals"]["turns_with_fusion"], g["totals"]["turns"])
        if r["strategy"] is None:
            add(g, "strategy_change", "changed", None, None, "null:policy_without_search")
        else:
            add(g, "strategy_change", "changed", r["strategy"]["changed"], r["strategy"]["valid"])
        add(g, "relic_diversity", "distinct_combos", r["relic_distinct"], r["relic_complete"])
        for rid in sorted(g["rewards"]["offered"]):
            add(g, "reward_pick", rid, g["rewards"]["taken"].get(rid, 0), g["rewards"]["offered"][rid], "first_candidate_policy")
    return out


def csv_text(rows):
    buf = io.StringIO()
    w = csv.writer(buf, lineterminator="\n")
    w.writerow(CSV_COLUMNS)
    for r in rows:
        w.writerow(["" if r[k] is None else (repr(r[k]) if isinstance(r[k], float) else r[k]) for k in CSV_COLUMNS])
    return buf.getvalue()


# ---------------------------------------------------------------- 표 (Markdown)

def table(header, rows):
    lines = ["| " + " | ".join(header) + " |", "|" + "|".join("---" for _ in header) + "|"]
    for r in rows:
        lines.append("| " + " | ".join(str(x) for x in r) + " |")
    return "\n".join(lines)


def cls_cells(d):
    return [d.get(k, 0) for k in CLASSES]


def low_cards(by):
    """탐색 정책(A) 중 하나라도 저선택으로 판정된 카드 id (메타 순서)."""
    out = []
    for p in SEARCH_POLICIES:
        g = by.get((BASE_VARIANT, p))
        if g:
            for cid in g["card_ids"]:
                if "저선택" in g["cards"][cid]["flags"] and cid not in out:
                    out.append(cid)
    return out


def low_fusions(by):
    out = []
    for p in SEARCH_POLICIES:
        g = by.get((BASE_VARIANT, p))
        if g:
            for fid in g["base_fusion_ids"]:
                if "저선택" in g["fusions"][fid]["flags"] and fid not in out:
                    out.append(fid)
    return out


def plan_text(plan):
    fstart = {int(f[0]): f[1] for f in plan["f"]}
    parts, i = [], 0
    s = plan["s"]
    while i < len(s):
        def lab(x):
            return x[2] if x[0] == "c" else ("기본 방어" if x[0] == "g" else "빈 칸")
        if i in fstart:
            parts.append("[%s+%s → %s]" % (lab(s[i]), lab(s[i + 1]), fstart[i]))
            i += 2
        else:
            parts.append(lab(s[i]))
            i += 1
    return " / ".join(parts)


def result_text(r):
    return "결과 %s, 적 HP -%d(남은 %d), 내 HP %+d(남은 %d), 유효 노출 %d(노출 %d)·화상 %d·저주 %d, 쓰지 못한 방어 %d" % (
        r["outcome"], r["enemy_hp_loss"], r["enemy_hp_after"], r["player_hp_change"], r["player_hp"],
        r["expose_eff"], r["expose_raw"], r["burn"], r["curse"], r["guard_left_unused"])


def example_text(e, path):
    st = e["state"]
    lines = [
        "- **%s `%s` → 대체 계획이 `%s`** (정책 %s, 평가 규칙 %s, 시드 %d, 전투 %d, 누적 턴 %d; 출처 `%s`)" % (
            e["kind"], e["key"], e["class_alt_vs_actual"], e["policy"], e["rules"], e["seed"], e["battle"], e["seq"], path),
        "  - 상태: 손패 `%s`, 적 %s(%s, %s) HP %d·방어 %d·공격 보정 %d·이번 턴 공격 %s, 내 HP %d/%d·방어 %d, 노출 %d·화상 %d·저주 %d, 유물 %s, 강화 %s, 슬롯 예산 %d, 두 계획 합법 %s" % (
            ", ".join(st["hand"]), st["enemy_id"], st["enemy_element"], st["enemy_tier"], st["enemy_hp"], st["enemy_armor"],
            st["enemy_attack_bonus"], json.dumps([int(x) for x in st["enemy_row"]]), st["player_hp"], st["player_max_hp"], st["guard"],
            st["expose"], st["burn"], st["curse"], json.dumps(st["relics"], ensure_ascii=False),
            json.dumps(st["upgrades"], ensure_ascii=False, sort_keys=True), e["slot_budget"], "예" if e["both_legal"] else "아니오"),
        "  - 실제 계획: %s → %s" % (plan_text(e["actual_plan"]), result_text(e["actual_result"])),
        "  - 대체 계획: %s → %s" % (plan_text(e["alt_plan"]), result_text(e["alt_result"])),
    ]
    return "\n".join(lines)


def pick_example(examples, kind, key_prefix, cls):
    for e in examples:
        if e["kind"] == kind and e["class_alt_vs_actual"] == cls and (e["key"] == key_prefix or e["key"].startswith(key_prefix)):
            return e
    return None


def build_blocks(groups, cmp, examples, baseline, paths):
    by = {(g["variant"], g["policy"]): g for g in groups}
    blocks = {}
    lows = low_cards(by)
    lowf = low_fusions(by)

    # --- 선행 검증·입력 점검
    rows = []
    for g in groups:
        bad = [k for k, v in g["checks"].items() if not v]
        rows.append([g["variant"], g["policy"], g["runs"], "%d~%d" % tuple(g["seeds"]) if g["seeds"] else NA,
                     "예" if g["checks"]["no_duplicate_seeds"] else "아니오",
                     ", ".join(g["experiments_on"]) if g["experiments_on"] else "전부 꺼짐",
                     g["totals"]["turns"], "통과" if not bad else "실패: " + ",".join(bad)])
    txt = table(["변형", "정책", "회차 수", "시드", "중복 없음", "켜진 실험 (meta.json)", "제출 턴", "검산"], rows)
    if baseline is None:
        txt += "\n\nA 회귀 대조: `baseline_check.json` 없음 — 확인 안 됨."
    else:
        txt += "\n\nA 회귀 대조 (`%s`): ok = `%s`, 기대 키 %s, 일치 %s, 불일치 %s, 원기록 누락 %s, 새 실행 누락 %s, 중복 %s, 그 밖의 필드 차이 행 %s." % (
            paths["baseline"], json.dumps(baseline.get("ok")), baseline.get("expected_keys"), baseline.get("matched"),
            baseline.get("mismatch_count"), len(baseline.get("missing_in_baseline", [])), len(baseline.get("missing_in_new", [])),
            baseline.get("duplicate_count"), baseline.get("other_field_diffs_info", {}).get("count"))
    blocks["prereq"] = txt

    # --- 배분 풀 대조
    g0 = by.get((BASE_VARIANT, "greedy")) or groups[0]
    rows = []
    for cid in g0["card_ids"]:
        c = g0["cards"][cid]
        rows.append([cid, c["element"], c["effect"], "예" if c["excluded_by_effect"] else "아니오", "예" if c["in_deal_pool"] else "아니오"]
                    + [by[(BASE_VARIANT, p)]["cards"][cid]["dealt"] if (BASE_VARIANT, p) in by else NA for p in POLICIES])
    blocks["deal_pool"] = ("`GameData.DEAL_EXCLUDED_EFFECTS` = `%s`, 실제 `deal_pool` = %d종 (meta.json).\n\n" % (
        json.dumps(g0["deal_excluded_effects"]), len(g0["deal_pool"]))
        + table(["카드 id", "원소", "효과", "제외 효과에 해당", "deal_pool 에 있음"] + ["배분 장수 (%s)" % p for p in POLICIES], rows))

    # --- A 카드·융합 표 (정책별)
    for p in POLICIES:
        g = by.get((BASE_VARIANT, p))
        if not g:
            continue
        rows = []
        for cid in g["card_ids"]:
            c = g["cards"][cid]
            rows.append([cid, c["deal_status"], c["dealt"], frac(c["picked"], c["dealt"]), frac(c["picked_ind"], c["dealt"]),
                         frac(c["picked_mat"], c["dealt"]), frac(c["exec_ind"] + c["exec_mat"], c["picked"]),
                         ", ".join(c["flags"]) if c["flags"] else "-"])
        blocks["cards_" + p] = table(["카드 id", "배분", "배분 기회(장)", "선택 (선택/기회)", "개별 사용 (/기회)", "융합 재료 (/기회)",
                                      "실제 발동 (/선택)", "판정"], rows)
        rows = []
        for fid in g["base_fusion_ids"]:
            f = g["fusions"][fid]
            rows.append([fid, "%s → %s" % (f["a"], f["b"]), f["opp_turns"], frac(f["plan_turns"], f["opp_turns"]),
                         frac(f["submitted"], g["totals"]["fusion_total"]), frac(f["executed"], f["submitted"]),
                         ", ".join(f["flags"]) if f["flags"] else "-"])
        extra = [fid for fid in g["fusions"] if fid not in g["base_fusion_ids"]]
        blocks["fusions_" + p] = table(["융합 id", "순서쌍 (앞 → 뒤)", "합법 기회(턴)", "선택 턴 (/기회)", "제출 점유 (제출/전체 융합)",
                                        "실제 발동 (/제출)", "판정"], rows) + (
            "\n\n기존 6종 외 레시피: %s" % ", ".join(extra) if extra else "")

    # --- 판정 요약
    rows = []
    for p in POLICIES:
        g = by.get((BASE_VARIANT, p))
        if not g:
            continue
        for cid in g["card_ids"]:
            c = g["cards"][cid]
            for fl in c["flags"]:
                rows.append([p, "카드", cid, fl, frac(c["picked"], c["dealt"])])
        for fid in g["base_fusion_ids"]:
            f = g["fusions"][fid]
            for fl in f["flags"]:
                rows.append([p, "융합", fid, fl, ("기회 대비 " + frac(f["plan_turns"], f["opp_turns"])) if fl != "집중" else ("점유 " + frac(f["submitted"], g["totals"]["fusion_total"]))])
    blocks["flags"] = (table(["정책", "종류", "id", "판정", "분자/분모"], rows) if rows else "판정된 항목 없음.") + (
        "\n\n탐색 정책(greedy·survival) 기준 저선택 카드: %s. 저선택 융합: %s." % (
            ", ".join("`%s`" % c for c in lows) if lows else "없음", ", ".join("`%s`" % f for f in lowf) if lowf else "없음"))

    # --- 고정 상태 단일 턴: 카드 대체 (규칙 A, A 상태)
    rows = []
    for p in POLICIES:
        t = cmp.get((BASE_VARIANT, p, BASE_VARIANT))
        if not t:
            continue
        for cid in by[(BASE_VARIANT, p)]["card_ids"]:
            c = t["cards"][cid]
            rows.append([p, cid, c["unpicked_in_hand"], c["sub_pairs"]] + cls_cells(c["sub"]) + cls_cells(c["sub_turn_best"]))
    blocks["turn_cards"] = table(["정책", "넣은 카드 X", "미선택 기회(장)", "비교 쌍"] + ["쌍: " + k for k in CLASSES] + ["기회별 최선: " + k for k in CLASSES], rows)

    # --- 저선택 카드 상세
    parts = []
    for cid in lows:
        rows = []
        for p in POLICIES:
            t = cmp.get((BASE_VARIANT, p, BASE_VARIANT))
            if not t:
                continue
            c = t["cards"][cid]
            for y in sorted(c["sub_vs"], key=lambda k: (-sum(c["sub_vs"][k].values()), k)):
                rows.append([p, y, sum(c["sub_vs"][y].values())] + cls_cells(c["sub_vs"][y]))
        parts.append("**`%s` 를 넣고 뺀 대상별** (규칙 A, 대체 계획 vs 실제 계획)\n\n" % cid
                     + table(["정책", "뺀 대상 Y", "비교 쌍"] + CLASSES, rows))
        rows = []
        for p in POLICIES:
            t = cmp.get((BASE_VARIANT, p, BASE_VARIANT))
            if not t:
                continue
            c = t["cards"][cid]
            for cond in sorted(c["sub_by_cond"]):
                rows.append([p, cond, sum(c["sub_by_cond"][cond].values())] + cls_cells(c["sub_by_cond"][cond]))
        parts.append("**`%s` 적용 조건별** (armor>expose = 적 고정 방어가 현재 노출보다 큼, x_weak = X 원소가 적의 약점)\n\n" % cid
                     + table(["정책", "조건", "비교 쌍"] + CLASSES, rows))
        rows = []
        for p in POLICIES:
            t = cmp.get((BASE_VARIANT, p, BASE_VARIANT))
            if not t:
                continue
            c = t["cards"][cid]
            for ek in sorted(c["sub_by_enemy"]):
                rows.append([p, ek, sum(c["sub_by_enemy"][ek].values())] + cls_cells(c["sub_by_enemy"][ek]))
        parts.append("**`%s` 적·등급별**\n\n" % cid + table(["정책", "적|등급", "비교 쌍"] + CLASSES, rows))
    rows = []
    for p in POLICIES:
        t = cmp.get((BASE_VARIANT, p, BASE_VARIANT))
        if not t:
            continue
        for cid in by[(BASE_VARIANT, p)]["card_ids"]:
            c = t["cards"][cid]
            rows.append([p, cid, c["picked_individual"]] + cls_cells(c["guard_instead"]))
    parts.append("**개별 사용한 카드를 기본 방어로 바꿨을 때** (규칙 A. dominates/equal = 그 카드가 기본 방어보다 나은 점이 없었던 턴)\n\n"
                 + table(["정책", "개별 사용 카드", "비교 쌍"] + ["기본 방어가 " + k for k in CLASSES], rows))
    blocks["turn_low_detail"] = "\n\n".join(parts)

    # --- 융합: 풀기 / 강제 삽입 / 순서 뒤집기
    rows = []
    for p in POLICIES:
        t = cmp.get((BASE_VARIANT, p, BASE_VARIANT))
        if not t:
            continue
        for fid in by[(BASE_VARIANT, p)]["base_fusion_ids"]:
            f = t["fusions"][fid]
            rows.append([p, fid, f["in_plan"]] + cls_cells(f["unfuse_instead"]) + [f["opp_not_in_plan"]] + cls_cells(f["force_best"]))
    txt = table(["정책", "융합 F", "제출한 융합"] + ["풀면 " + k for k in CLASSES] + ["합법인데 미제출(턴)"] + ["넣으면(최선) " + k for k in CLASSES], rows)
    rows = []
    for p in POLICIES:
        t = cmp.get((BASE_VARIANT, p, BASE_VARIANT))
        if not t:
            continue
        for key in sorted(t["reverse"]):
            rows.append([p, key.replace(">", " → "), sum(t["reverse"][key].values())] + cls_cells(t["reverse"][key]))
    txt += "\n\n**제출한 융합의 두 슬롯 순서를 뒤집어 다른 레시피가 되는 경우** (규칙 A)\n\n" + (
        table(["정책", "제출 → 뒤집은 레시피", "비교 쌍"] + ["뒤집으면 " + k for k in CLASSES], rows) if rows else "해당 사례 없음.")
    blocks["turn_fusions"] = txt

    # --- 사례 로그
    ex_parts = []
    wanted = []
    for cid in lows:
        wanted += [("sub", cid + ">", "dominated", (BASE_VARIANT, "greedy", BASE_VARIANT)),
                   ("sub", cid + ">", "tradeoff", (BASE_VARIANT, "greedy", BASE_VARIANT)),
                   ("sub", cid + ">", "dominates", (BASE_VARIANT, "simple", BASE_VARIANT)),
                   ("guard", cid, "dominates", (BASE_VARIANT, "simple", BASE_VARIANT))]
    for fid in lowf:
        wanted += [("reverse", ">" + fid, "dominated", (BASE_VARIANT, "greedy", BASE_VARIANT)),
                   ("force", fid, "dominated", (BASE_VARIANT, "greedy", BASE_VARIANT)),
                   ("force", fid, "tradeoff", (BASE_VARIANT, "greedy", BASE_VARIANT)),
                   ("reverse", ">" + fid, "tradeoff", (BASE_VARIANT, "greedy", "F_roles"))]
    for cid in lows:
        wanted += [("sub", cid + ">", "tradeoff", (BASE_VARIANT, "greedy", "G_card_roles")),
                   ("sub", cid + ">", "dominates", (BASE_VARIANT, "greedy", "G_card_roles"))]
    for kind, key, cls, ck in wanted:
        exs = examples.get(ck, [])
        found = None
        for e in exs:
            if e["kind"] != kind or e["class_alt_vs_actual"] != cls:
                continue
            if (key.startswith(">") and e["key"].endswith(key)) or (key.endswith(">") and e["key"].startswith(key)) or e["key"] == key:
                found = e
                break
        if found is not None:
            ex_parts.append(example_text(found, "%s/%s__%s__rules_%s.examples.jsonl" % (paths["turn_cmp"], ck[0], ck[1], ck[2])))
    blocks["examples"] = "\n".join(ex_parts) if ex_parts else "사례 없음."

    # --- 회차 비교 (같은 정책·같은 시드)
    rows = []
    paired_out = {}
    for p in POLICIES:
        a = by.get((BASE_VARIANT, p))
        for v in VARIANTS:
            g = by.get((v, p))
            if not g:
                continue
            r = g["run"]
            pr = paired(a, g) if (a and v != BASE_VARIANT) else None
            if pr:
                paired_out["%s|%s" % (v, p)] = pr
            rows.append([p, v, frac(r["wins"], r["runs"]), "%d/%d = %s" % (r["turn_sum"], r["runs"], mean1(r["turn_sum"], r["runs"])),
                         frac(g["totals"]["turns_with_fusion"], g["totals"]["turns"]),
                         frac(r["strategy"]["changed"], r["strategy"]["valid"]) if r["strategy"] else NA + " (탐색 없는 정책)",
                         frac(r["relic_distinct"], r["relic_complete"]),
                         "-" if not pr else "%d / %d" % (pr["loss_to_win"], pr["win_to_loss"]),
                         "-" if not pr else "%d / %d" % (pr["turns_changed"], pr["common_seeds"])])
    blocks["cmp_runs"] = table(["정책", "변형", "승률 (승/회차)", "전투 턴 (합/회차 = 평균)", "융합 사용률 (융합 있는 턴/제출 턴)",
                                "전략 변화율 (변경/유효 비교)", "빌드 다양성 (고유 유물 조합/종료 회차)",
                                "A 대비 패→승 / 승→패 (시드 수)", "턴 수가 달라진 시드 / 공통 시드"], rows)

    # --- 카드별 선택률 비교
    rows = []
    for p in POLICIES:
        a = by.get((BASE_VARIANT, p))
        if not a:
            continue
        for cid in a["card_ids"]:
            row = [p, cid]
            for v in VARIANTS:
                g = by.get((v, p))
                row.append(frac(g["cards"][cid]["picked"], g["cards"][cid]["dealt"]) if g else NA)
            rows.append(row)
    blocks["cmp_cards"] = table(["정책", "카드 id"] + ["%s 선택 (선택/기회)" % v for v in VARIANTS], rows)

    # --- 융합 비교
    rows = []
    for p in POLICIES:
        a = by.get((BASE_VARIANT, p))
        if not a:
            continue
        for fid in a["base_fusion_ids"]:
            row = [p, fid]
            for v in VARIANTS:
                g = by.get((v, p))
                if not g:
                    row += [NA, NA]
                    continue
                f = g["fusions"][fid]
                row += [frac(f["submitted"], g["totals"]["fusion_total"]), frac(f["plan_turns"], f["opp_turns"])]
            rows.append(row)
    hdr = ["정책", "융합 id"]
    for v in VARIANTS:
        hdr += ["%s 점유 (제출/전체)" % v, "%s 기회 대비 (선택 턴/기회 턴)" % v]
    blocks["cmp_fusions"] = table(hdr, rows)

    # --- 보상 선택률
    rows = []
    relic_ids = sorted({rid for g in groups for rid in g["rewards"]["offered"]})
    for p in POLICIES:
        row = [p, "(보상 화면 수 / 제시 합 / 선택 합)"]
        for v in VARIANTS:
            g = by.get((v, p))
            row.append("%d / %d / %d" % (g["rewards"]["screens"], sum(g["rewards"]["offered"].values()), sum(g["rewards"]["taken"].values())) if g else NA)
        rows.append(row)
        for rid in relic_ids:
            row = [p, rid]
            for v in VARIANTS:
                g = by.get((v, p))
                row.append(frac(g["rewards"]["taken"].get(rid, 0), g["rewards"]["offered"].get(rid, 0)) if g and g["rewards"]["offered"].get(rid, 0) else NA)
            rows.append(row)
    blocks["cmp_rewards"] = ("제약: 자동 정책은 보상 화면에서 **항상 첫 번째 후보**를 고른다. 아래 값은 '제시 순서상 첫 자리에 온 비율'이며 선호를 뜻하지 않는다.\n\n"
                             + table(["정책", "유물 id"] + ["%s 선택 (선택/제시)" % v for v in VARIANTS], rows))

    # --- 고정 상태 단일 턴 비교: 같은 A 상태·같은 두 계획을 규칙만 바꿔 평가
    rows = []
    for p in POLICIES:
        for rules in VARIANTS:
            t = cmp.get((BASE_VARIANT, p, rules))
            if not t:
                continue
            for key in sorted(t["reverse"]):
                rows.append([p, rules, "뒤집기 " + key.replace(">", " → "), sum(t["reverse"][key].values())] + cls_cells(t["reverse"][key]))
            for fid in lowf:
                f = t["fusions"].get(fid)
                if f:
                    rows.append([p, rules, "미제출 `%s` 넣기(턴별 최선)" % fid, sum(f["force_best"].values())] + cls_cells(f["force_best"]))
            for cid in lows:
                c = t["cards"][cid]
                rows.append([p, rules, "`%s` 대체(쌍)" % cid, c["sub_pairs"]] + cls_cells(c["sub"]))
                rows.append([p, rules, "`%s` 대체(기회별 최선)" % cid, sum(c["sub_turn_best"].values())] + cls_cells(c["sub_turn_best"]))
                rows.append([p, rules, "`%s` 개별 사용 → 기본 방어" % cid, c["picked_individual"]] + cls_cells(c["guard_instead"]))
    blocks["cmp_turn"] = ("상태·손패·실제 제출 계획은 전부 변형 A 의 턴 기록이다. '평가 규칙' 열만 바뀐다 (A = 현행, F_roles = `fusion_roles`, G_card_roles = `card_roles`).\n\n"
                          + table(["정책", "평가 규칙", "비교", "비교 수"] + ["대체 계획이 " + k for k in CLASSES], rows))

    # --- 단일 턴 도구 점검
    rows = []
    for key in sorted(cmp, key=lambda k: (p02.order_key(k[1], POLICIES), VARIANTS.index(k[2]) if k[2] in VARIANTS else 9)):
        t = cmp[key]
        rp = t["replay"]
        rows.append([key[0], key[1], key[2], t["turns"], t["pairs_evaluated"], t["pairs_illegal_skipped"], t["actual_illegal"],
                     ("%d/%d" % (rp["match"], rp["checked"])) if rp["applies"] else NA + " (규칙이 출처와 다름)",
                     t["state_changed_by_evaluation"], "예" if t["copy_scope"]["ok"] else "아니오"])
    blocks["turn_tool_checks"] = table(["상태 출처", "정책", "평가 규칙", "턴", "평가한 쌍", "불법이라 건너뜀", "실제 계획 불법",
                                        "기록 재현 일치 (실행 결과)", "평가로 원본 상태 변경", "copy() 범위 확인"], rows)
    return blocks, paired_out, lows, lowf


def blocks_to_text(blocks):
    out = []
    for name, body in blocks.items():
        out.append("<!-- AUTO:%s -->\n%s\n<!-- /AUTO:%s -->" % (name, body, name))
    return "\n\n".join(out) + "\n"


AUTO_RE = re.compile(r"<!-- AUTO:([a-z_0-9]+) -->\n(.*?)\n<!-- /AUTO:\1 -->", re.S)


def write_doc(doc_path, blocks):
    with open(doc_path, encoding="utf-8") as f:
        text = f.read()
    missing = []

    def sub(m):
        name = m.group(1)
        if name not in blocks:
            missing.append(name)
            return m.group(0)
        return "<!-- AUTO:%s -->\n%s\n<!-- /AUTO:%s -->" % (name, blocks[name], name)

    new = AUTO_RE.sub(sub, text)
    with open(doc_path, "w", encoding="utf-8", newline="\n") as f:
        f.write(new)
    return missing


def check_doc(doc_path, blocks):
    with open(doc_path, encoding="utf-8") as f:
        text = f.read()
    found = {m.group(1): m.group(2) for m in AUTO_RE.finditer(text)}
    diff = [n for n in blocks if found.get(n) != blocks[n]]
    unknown = [n for n in found if n not in blocks]
    return found, diff, unknown


# ---------------------------------------------------------------- main

def load_cmp(cmp_dir):
    cmp, examples = {}, {}
    if not os.path.isdir(cmp_dir):
        return cmp, examples
    for name in sorted(os.listdir(cmp_dir)):
        m = re.match(r"^(.+)__(.+)__rules_(.+)\.json$", name)
        if not m:
            continue
        with open(os.path.join(cmp_dir, name), encoding="utf-8") as f:
            cmp[(m.group(1), m.group(2), m.group(3))] = json.load(f)
        ex_path = os.path.join(cmp_dir, name[:-len(".json")] + ".examples.jsonl")
        if os.path.exists(ex_path):
            examples[(m.group(1), m.group(2), m.group(3))] = p02.read_jsonl(ex_path)
    return cmp, examples


def run(a):
    loaded, issues = p02.load_input(a.input)
    if not loaded:
        print("입력 없음: " + a.input)
        return 2
    keys = sorted(loaded, key=lambda k: (VARIANTS.index(k[0]) if k[0] in VARIANTS else 99, p02.order_key(k[1], POLICIES)))
    groups = [audit_group(v, p, loaded[(v, p)]) for (v, p) in keys]
    cmp, examples = load_cmp(a.turn_cmp)
    baseline = None
    bpath = os.path.join(a.out, "baseline_check.json")
    if os.path.exists(bpath):
        with open(bpath, encoding="utf-8") as f:
            baseline = json.load(f)
    paths = {"baseline": bpath.replace("\\", "/"), "turn_cmp": a.turn_cmp.replace("\\", "/")}
    blocks, paired_out, lows, lowf = build_blocks(groups, cmp, examples, baseline, paths)
    rows = csv_rows(groups)
    cmp_checks = {"%s|%s|%s" % k: {
        "replay_ok": (not t["replay"]["applies"]) or (t["replay"]["mismatch"] == 0 and t["replay"]["match"] == t["replay"]["checked"]),
        "state_unchanged": t["state_changed_by_evaluation"] == 0, "copy_scope_ok": bool(t["copy_scope"]["ok"]),
        "no_illegal": t["pairs_illegal_skipped"] == 0 and t["actual_illegal"] == 0} for k, t in cmp.items()}
    checks_ok = all(all(g["checks"].values()) for g in groups) and all(all(c.values()) for c in cmp_checks.values())
    doc = {
        "task": "P0-03",
        "note": "자동 정책(simple/greedy/survival)의 선택을 센 값이다. 사람의 선택·재미의 근거가 아니다.",
        "input_dir": a.input.replace("\\", "/"), "turn_cmp_dir": a.turn_cmp.replace("\\", "/"),
        "thresholds": {"low_card_rate_lt": LOW_CARD_RATE, "low_card_min_dealt": LOW_CARD_MIN_DEALT, "high_card_rate_ge": HIGH_CARD_RATE,
                       "low_fusion_opp_rate_lt": LOW_FUSION_RATE, "low_fusion_min_opp_turns": LOW_FUSION_MIN_OPP,
                       "high_fusion_share_ge": HIGH_FUSION_SHARE, "high_fusion_min_total": HIGH_FUSION_MIN_TOTAL},
        "zero_denominator": "분모가 0 이면 rate 는 JSON null, CSV 빈칸, 표 '해당 없음'",
        "rounding": "rate 는 소수 6자리 반올림(Python round). 표의 백분율은 정수 분자·분모에서 계산한 소수 첫째 자리('%.1f'), 평균 턴은 소수 둘째 자리('%.2f').",
        "low_cards_search_policies": lows, "low_fusions_search_policies": lowf,
        "groups": groups, "paired_vs_A": paired_out, "turn_cmp_checks": cmp_checks,
        "input_issues": issues, "checks_ok": checks_ok, "columns": CSV_COLUMNS, "rows": rows,
    }
    os.makedirs(a.out, exist_ok=True)
    with open(os.path.join(a.out, "audit.json"), "w", encoding="utf-8", newline="\n") as f:
        json.dump(doc, f, ensure_ascii=False, indent=1)
        f.write("\n")
    with open(os.path.join(a.out, "audit.csv"), "w", encoding="utf-8", newline="") as f:
        f.write(csv_text(rows))
    with open(os.path.join(a.out, "audit_tables.md"), "w", encoding="utf-8", newline="\n") as f:
        f.write(blocks_to_text(blocks))
    print("groups=%d turn_cmp=%d csv_rows=%d blocks=%d checks_ok=%s" % (len(groups), len(cmp), len(rows), len(blocks), checks_ok))
    for g in groups:
        bad = [k for k, v in g["checks"].items() if not v]
        if bad:
            print("검산 실패 %s/%s: %s" % (g["variant"], g["policy"], ",".join(bad)))
    for k, c in cmp_checks.items():
        bad = [n for n, v in c.items() if not v]
        if bad:
            print("단일 턴 점검 실패 %s: %s" % (k, ",".join(bad)))
    code = 0 if checks_ok else 1
    if a.write_doc:
        missing = write_doc(a.doc, blocks)
        print("write-doc: %s (문서에만 있는 구간 %s)" % (a.doc, missing or "없음"))
    if a.check_doc:
        found, diff, unknown = check_doc(a.doc, blocks)
        print("check-doc: 문서 AUTO 구간 %d개, 다시 만든 표 %d개, 불일치 %s, 문서에만 있는 구간 %s" % (len(found), len(blocks), diff or "없음", unknown or "없음"))
        if diff or unknown:
            code = 1
    return code


def self_test():
    passed, failed = [0], [0]

    def check(ok, msg):
        if ok:
            passed[0] += 1
        else:
            failed[0] += 1
            print("FAIL: " + msg)

    meta = {"card_ids": ["flare", "gust", "wall", "never"], "base_fusion_ids": ["fire_fire", "wind_fire"],
            "deal_pool": ["flare", "gust", "wall"], "deal_excluded_effects": ["cleanse"],
            "card_info": {"flare": {"element": "fire", "effect": "damage"}, "gust": {"element": "wind", "effect": "damage"},
                          "wall": {"element": "earth", "effect": "guard"}, "never": {"element": "light", "effect": "cleanse"}},
            "fusion_pairs": {"fire_fire": {"a": "fire", "b": "fire"}, "wind_fire": {"a": "wind", "b": "fire"}},
            "experiments": {"card_roles": False, "recipe": ""}}
    t1 = {"hand": ["flare", "flare", "gust", "wall"], "fuse_opp": ["fire_fire", "wind_fire"],
          "plan": {"s": [["c", 0, "flare"], ["c", 1, "flare"], ["c", 2, "gust"], ["g"]], "f": [[0, "fire_fire"]]},
          "exec": [[1, "fusion", "fire_fire", 54]], "after": "victory", "contrast_plan": None, "skip": ""}
    t2 = {"hand": ["flare", "wall", "gust", "wall"], "fuse_opp": ["wind_fire"],
          "plan": {"s": [["c", 0, "flare"], ["c", 2, "gust"], ["c", 1, "wall"], ["e"]], "f": []},
          "exec": [[0, "card", "flare", 24], [1, "card", "gust", 16], [2, "card", "wall", 0]], "after": "ongoing", "contrast_plan": None, "skip": ""}
    c = p02.new_counters(meta["card_ids"])
    for t in (t1, t2):
        p02.count_turn(c, t)
    m = {k: c[k] for k in ("hand_seen", "plan_cards", "fusion_recipes", "fusion_total", "turns_submitted", "turns_with_fusion", "guard_slots", "empty_slots")}
    m.update({"state_mutations": 0, "strategy": None, "strategy_reason": "policy_without_search"})
    row = {"variant": "A", "policy": "simple", "seed": 0, "outcome": "victory", "turns": 2, "relic_ids": ["a"], "p0_02": m,
           "cards": {"flare": 1, "gust": 1, "wall": 1}, "fusions": {"fire_fire": 1},
           "p0_03": {"reward_screens": 1, "reward_offered": {"a": 1, "b": 1}, "reward_taken": {"a": 1}}}
    g = audit_group("A", "simple", {"meta": meta, "rows": [row], "turns": [t1, t2], "dups": []})
    cd, fd = g["cards"], g["fusions"]
    check((cd["flare"]["dealt"], cd["flare"]["picked"], cd["flare"]["picked_ind"], cd["flare"]["picked_mat"]) == (3, 3, 1, 2), "flare: 기회 3, 선택 3 = 개별 1 + 재료 2")
    check((cd["flare"]["exec_ind"], cd["flare"]["exec_mat"]) == (1, 2), "flare 발동: 개별 1, 재료 2")
    check((cd["gust"]["picked"], cd["gust"]["exec_ind"]) == (2, 1), "gust: 제출 2, 처치로 실행 안 된 슬롯은 발동 제외")
    check(cd["never"]["deal_status"] == "배분 제외" and cd["never"]["dealt"] == 0, "배분 제외 카드 구분")
    check(cd["wall"]["deal_status"] == "배분됨" and "표본 부족" in cd["wall"]["flags"], "표본 부족 표시")
    check((fd["fire_fire"]["opp_turns"], fd["fire_fire"]["plan_turns"], fd["fire_fire"]["submitted"], fd["fire_fire"]["executed"]) == (1, 1, 1, 1), "fire_fire: 기회 1, 선택 1, 발동 1")
    check((fd["wind_fire"]["opp_turns"], fd["wind_fire"]["plan_turns"]) == (2, 0), "wind_fire: 기회 2, 선택 0")
    bad = [k for k, v in g["checks"].items() if not v]
    check(bad == ["seeds_exactly_0_59", "card_ids_12", "base_fusions_6"], "소형 입력(카드 4·융합 2·시드 1개)은 범위·개수 검산만 실패: %s" % bad)
    check(pct(0, 0) == NA and pct(1, 3) == "33.3%" and rate(0, 0) is None, "분모 0 → 해당 없음 / null")
    rows = csv_rows([g])
    line = [l for l in csv_text(rows).splitlines() if ",card_pick,never," in l][0]
    check(line == "A,simple,card_pick,never,0,0,,배분 제외;표본 부족", "분모 0 은 CSV 빈칸 ('%s')" % line)
    sc = [r for r in rows if r["metric"] == "strategy_change"][0]
    check(sc["numerator"] is None and sc["rate"] is None, "탐색 없는 정책의 전략 변화율은 null")
    rw = {r["key"]: r for r in rows if r["metric"] == "reward_pick"}
    check(rw["a"]["rate"] == 1.0 and rw["b"]["rate"] == 0.0, "보상 선택률 = 선택/제시")
    # 임계값 판정
    big = {"hand": ["flare"] * 4, "fuse_opp": ["fire_fire"], "plan": {"s": [["g"], ["g"], ["g"], ["g"]], "f": []}, "exec": [], "after": "ongoing"}
    g2 = audit_group("A", "greedy", {"meta": meta, "rows": [], "turns": [big] * 60, "dups": []})
    check("저선택" in g2["cards"]["flare"]["flags"] and "저선택" in g2["fusions"]["fire_fire"]["flags"], "기회 충분 + 선택 0 → 저선택")
    broken = json.loads(json.dumps(t1))
    broken["fuse_opp"] = []
    g3 = audit_group("A", "simple", {"meta": meta, "rows": [row], "turns": [broken, t2], "dups": []})
    check(not g3["checks"]["submitted_fusions_were_legal_opportunities"], "기회에 없는 융합 제출을 검산이 검출")
    # 문서 구간 교체·검사
    blocks = {"x": "| a |\n|---|\n| 1 |"}
    text = "머리\n\n<!-- AUTO:x -->\n옛 내용\n<!-- /AUTO:x -->\n\n꼬리\n"
    new = AUTO_RE.sub(lambda mm: "<!-- AUTO:%s -->\n%s\n<!-- /AUTO:%s -->" % (mm.group(1), blocks[mm.group(1)], mm.group(1)), text)
    check({mm.group(1): mm.group(2) for mm in AUTO_RE.finditer(new)} == blocks and new.startswith("머리") and new.endswith("꼬리\n"), "AUTO 구간 교체 후 다시 읽으면 같다")
    check(plan_text(t1["plan"]) == "[flare+flare → fire_fire] / gust / 기본 방어", "계획 표기")
    print("SELF-TEST: %d passed, %d failed" % (passed[0], failed[0]))
    return 0 if failed[0] == 0 else 1


def main(argv=None):
    ap = argparse.ArgumentParser(description="P0-03 밸런스 감사 집계")
    ap.add_argument("--input", default="captures/sim_p0_03/raw")
    ap.add_argument("--turn-cmp", default="captures/sim_p0_03/turn_cmp")
    ap.add_argument("--out", default="captures/sim_p0_03")
    ap.add_argument("--doc", default="docs/BALANCE_AUDIT.md")
    ap.add_argument("--write-doc", action="store_true")
    ap.add_argument("--check-doc", action="store_true")
    ap.add_argument("--self-test", action="store_true")
    a = ap.parse_args(argv)
    if a.self_test:
        return self_test()
    return run(a)


if __name__ == "__main__":
    for _stream in (sys.stdout, sys.stderr):
        try:
            _stream.reconfigure(errors="replace")
        except Exception:
            pass
    sys.exit(main())
