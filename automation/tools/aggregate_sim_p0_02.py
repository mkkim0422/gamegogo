#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""P0-02 시뮬 지표 집계 (Python 표준 라이브러리만 사용).

입력  : tests/sim_exp.gd 를 --metrics=1 로 돌려 만든 폴더 (--input)
          <변형>__<정책>__<from>_<to>.jsonl        회차별 결과 + "p0_02" 정수 카운터
          <변형>__<정책>__<from>_<to>.meta.json    카드·기존 융합·적 id 목록
          <변형>__<정책>__<from>_<to>.turns.jsonl  턴별 손패·제출 계획·대조 계획 (재계산 대조용)
기준  : captures/sim_v13 의 A__<정책>__*.jsonl 원기록 (--baseline). 읽기만 한다.
출력  : --out 폴더에 metrics.csv, metrics.json, baseline_check.json

지표 (전부 변형×정책별로 정수 분자·분모를 먼저 합산한 뒤 나눈다. 비율은 0~1, 분모 0 이면 JSON null / CSV 빈칸):
  card_usage        카드 id 가 제출 계획에 들어간 장수 / 그 id 가 최종 손패에 나온 장수        (표본 단위: 카드 1장)
  fusion_share      레시피 제출 횟수 / 전체 제출 융합 횟수                                    (표본 단위: 제출 융합 1회)
  fusion_turn_share 융합이 1개 이상 있는 제출 턴 수 / 전체 제출 턴 수                          (표본 단위: 턴)
  strategy_change   현재 적과 대조 적에서 정책의 계획이 달라진 비교 수 / 유효 비교 수          (표본 단위: 단일 턴 대조 비교)
  relic_diversity   고유 유물 조합 수 / 비교 가능한 종료 회차 수                              (표본 단위: 종료 회차)
  win_rate          승리 회차 수 / 전체 회차 수 ; battle_turns 는 전투 턴 합 / 회차 수 (평균, 비율 아님)

자동 정책의 선택을 센 값이다. 사람의 선택이나 재미의 근거가 아니다.

종료 코드: 0 = 정상, 1 = A 회귀 불일치 또는 내부 검산 실패, 2 = 입력 없음/인자 오류.
"""
import argparse
import csv
import glob
import io
import json
import os
import sys

VARIANT_ORDER = ["A", "B", "C_water_light", "C_dark_water", "C_wind_dark", "E",
                 "F_roles", "D_relics", "D_rewards", "D_combined"]
POLICY_ORDER = ["simple", "greedy", "survival"]
COMPLETE_OUTCOMES = ("victory", "defeat")
CSV_COLUMNS = ["variant", "policy", "metric", "key", "kind", "numerator", "denominator", "rate", "mean"]
EMPTY_COMBO = "(none)"
RATE_DIGITS = 6


# ---------------------------------------------------------------- 공통

def order_key(value, order):
    return (order.index(value), "") if value in order else (len(order), value)


def rate(num, den):
    """0~1 비율. 분모 0 이면 None."""
    if not den:
        return None
    return round(num / den, RATE_DIGITS)


def read_jsonl(path):
    out = []
    with open(path, encoding="utf-8-sig") as f:
        for line in f:
            line = line.strip()
            if line:
                out.append(json.loads(line))
    return out


# ---------------------------------------------------------------- 계획 서명 / 턴 재계산 (GDScript 계측과 같은 정의)

def plan_signature(plan):
    """슬롯 순서 + 카드 id / 기본 방어 / 빈 슬롯 + 융합 시작 위치·레시피 id. 손패 인덱스는 넣지 않는다."""
    slots = tuple(("c", s[2]) if s[0] == "c" else (s[0],) for s in plan["s"])
    fusions = tuple(sorted((int(f[0]), f[1]) for f in plan["f"]))
    return (slots, fusions)


def new_counters(card_ids=()):
    return {"hand_seen": {c: 0 for c in card_ids}, "plan_cards": {c: 0 for c in card_ids},
            "fusion_recipes": {}, "fusion_total": 0, "turns_submitted": 0, "turns_with_fusion": 0,
            "guard_slots": 0, "empty_slots": 0, "valid": 0, "changed": 0, "skipped": {}}


def count_turn(c, turn):
    """턴 기록 1개를 카운터에 더한다 (tests/sim_metrics_p0_02.gd record_turn 과 같은 규칙)."""
    for cid in turn["hand"]:
        c["hand_seen"][cid] = c["hand_seen"].get(cid, 0) + 1
    for s in turn["plan"]["s"]:
        if s[0] == "c":
            c["plan_cards"][s[2]] = c["plan_cards"].get(s[2], 0) + 1
        elif s[0] == "g":
            c["guard_slots"] += 1
        else:
            c["empty_slots"] += 1
    for f in turn["plan"]["f"]:
        c["fusion_recipes"][f[1]] = c["fusion_recipes"].get(f[1], 0) + 1
        c["fusion_total"] += 1
    c["turns_submitted"] += 1
    if turn["plan"]["f"]:
        c["turns_with_fusion"] += 1
    if turn.get("contrast_plan") is not None:
        c["valid"] += 1
        if plan_signature(turn["contrast_plan"]) != plan_signature(turn["plan"]):
            c["changed"] += 1
    elif turn.get("skip"):
        c["skipped"][turn["skip"]] = c["skipped"].get(turn["skip"], 0) + 1
    return c


def sum_run_counters(rows, card_ids=()):
    """회차 행의 p0_02 카운터 합산. 반환 (카운터, 전략 계측 여부, 전략 미계측 사유, 점검 값)."""
    c = new_counters(card_ids)
    has_strategy = False
    reasons = {}
    extra = {"state_mutations": 0, "recompute_mismatch": 0, "rows_without_metrics": 0}
    for r in rows:
        m = r.get("p0_02")
        if not isinstance(m, dict):
            extra["rows_without_metrics"] += 1
            continue
        for k in ("hand_seen", "plan_cards", "fusion_recipes"):
            for cid, n in m.get(k, {}).items():
                c[k][cid] = c[k].get(cid, 0) + int(n)
        for k in ("fusion_total", "turns_submitted", "turns_with_fusion", "guard_slots", "empty_slots"):
            c[k] += int(m.get(k, 0))
        extra["state_mutations"] += int(m.get("state_mutations", 0))
        sg = m.get("strategy")
        if isinstance(sg, dict):
            has_strategy = True
            c["valid"] += int(sg.get("valid", 0))
            c["changed"] += int(sg.get("changed", 0))
            extra["recompute_mismatch"] += int(sg.get("recompute_mismatch", 0))
            for k, n in sg.get("skipped", {}).items():
                c["skipped"][k] = c["skipped"].get(k, 0) + int(n)
        else:
            why = m.get("strategy_reason") or "unknown"
            reasons[why] = reasons.get(why, 0) + 1
    return c, has_strategy, reasons, extra


# ---------------------------------------------------------------- 유물 조합 / 회차 결과

def combo_key(relic_ids):
    return "+".join(sorted(relic_ids)) if relic_ids else EMPTY_COMBO


def is_complete(row):
    return row.get("outcome") in COMPLETE_OUTCOMES and isinstance(row.get("relic_ids"), list)


def relic_stats(rows):
    combos, holds = {}, {}
    by_outcome = {o: 0 for o in COMPLETE_OUTCOMES}
    distinct_by_outcome = {o: set() for o in COMPLETE_OUTCOMES}
    incomplete = {}
    for r in rows:
        if not is_complete(r):
            why = str(r.get("outcome", "missing_outcome"))
            if why in COMPLETE_OUTCOMES:
                why += "_without_relic_ids"
            incomplete[why] = incomplete.get(why, 0) + 1
            continue
        key = combo_key(r["relic_ids"])
        combos[key] = combos.get(key, 0) + 1
        by_outcome[r["outcome"]] += 1
        distinct_by_outcome[r["outcome"]].add(key)
        for rid in sorted(set(r["relic_ids"])):
            holds[rid] = holds.get(rid, 0) + 1
    return {"combos": combos, "holds": holds, "complete": sum(combos.values()), "by_outcome": by_outcome,
            "distinct_by_outcome": {o: len(s) for o, s in distinct_by_outcome.items()}, "incomplete": incomplete}


# ---------------------------------------------------------------- 그룹(변형×정책) 집계 → 행

def aggregate_group(variant, policy, rows, meta, turns=None, a_rows=None):
    """행 목록과 검산 결과를 돌려준다. rows: 회차 행(시드 중복 제거 후), turns: 턴 기록 또는 None."""
    card_ids = list(meta.get("card_ids") or [])
    base_fusions = list(meta.get("base_fusion_ids") or [])
    c, has_strategy, reasons, extra = sum_run_counters(rows, card_ids)
    out = []

    def add(metric, key, kind, num, den, mean=None, with_rate=True):
        out.append({"variant": variant, "policy": policy, "metric": metric, "key": key, "kind": kind,
                    "numerator": num, "denominator": den,
                    "rate": rate(num, den) if (with_rate and num is not None) else None, "mean": mean})

    # 1) 카드 사용률: 기본 카드 id 전부(0건 포함) + 목록에 없는 id 가 나오면 뒤에 정렬해서
    extra_cards = sorted(set(list(c["hand_seen"]) + list(c["plan_cards"])) - set(card_ids))
    for cid in card_ids + extra_cards:
        add("card_usage", cid, "base" if cid in card_ids else "unlisted",
            c["plan_cards"].get(cid, 0), c["hand_seen"].get(cid, 0))
    # 2) 융합 선택률: 기존 레시피 전부(0건 포함) + 실험 레시피는 별도 행, 분모는 전체 융합
    for rid in base_fusions:
        add("fusion_share", rid, "base", c["fusion_recipes"].get(rid, 0), c["fusion_total"])
    for rid in sorted(set(c["fusion_recipes"]) - set(base_fusions)):
        add("fusion_share", rid, "experiment", c["fusion_recipes"][rid], c["fusion_total"])
    add("fusion_turn_share", "turns_with_fusion", "", c["turns_with_fusion"], c["turns_submitted"])
    # 3) 전략 변화율 (단일 턴 대조). 탐색을 쓰지 않는 정책은 null + 사유
    if has_strategy:
        add("strategy_change", "changed", "", c["changed"], c["valid"])
        attempted = c["valid"] + sum(c["skipped"].values())
        for why in sorted(c["skipped"]):
            add("strategy_skipped", why, "", c["skipped"][why], attempted)
    else:
        why = ";".join(sorted(reasons)) if reasons else "no_metrics_in_input"
        add("strategy_change", "changed", "null:" + why, None, None)
    # 4) 유물 조합 다양성 (전체 회차 결과)
    rs = relic_stats(rows)
    add("relic_diversity", "distinct_combos", "", len(rs["combos"]), rs["complete"])
    for key in sorted(rs["combos"], key=lambda k: (-rs["combos"][k], k)):
        add("relic_combo", key, "", rs["combos"][key], rs["complete"])
    for rid in sorted(rs["holds"], key=lambda k: (-rs["holds"][k], k)):
        add("relic_hold", rid, "", rs["holds"][rid], rs["complete"])
    n = len(rows)
    for o in COMPLETE_OUTCOMES:
        add("end_sample", o, "complete", rs["by_outcome"][o], n)
        add("relic_diversity_by_outcome", o, "", rs["distinct_by_outcome"][o], rs["by_outcome"][o])
    for why in sorted(rs["incomplete"]):
        add("end_sample", why, "incomplete", rs["incomplete"][why], n)
    # 5) 회차 결과 (기존 정의: outcome == victory, turns = 전투 턴 합)
    wins = sum(1 for r in rows if r.get("outcome") == "victory")
    turn_sum = sum(int(r.get("turns", 0)) for r in rows)
    add("win_rate", "wins", "", wins, n)
    add("battle_turns", "turns_per_run", "mean_not_rate", turn_sum, n,
        mean=(round(turn_sum / n, RATE_DIGITS) if n else None), with_rate=False)
    if a_rows is not None:
        a_by_seed = {int(r["seed"]): r.get("outcome") for r in a_rows}
        common = [r for r in rows if int(r["seed"]) in a_by_seed]
        l2w = sum(1 for r in common if a_by_seed[int(r["seed"])] != "victory" and r.get("outcome") == "victory")
        w2l = sum(1 for r in common if a_by_seed[int(r["seed"])] == "victory" and r.get("outcome") != "victory")
        add("same_seed_vs_A", "loss_to_win", "", l2w, len(common))
        add("same_seed_vs_A", "win_to_loss", "", w2l, len(common))

    # --- 검산
    checks = {
        "card_rows_cover_base_ids": [r["key"] for r in out if r["metric"] == "card_usage" and r["kind"] == "base"] == card_ids,
        "fusion_rows_cover_base_ids": [r["key"] for r in out if r["metric"] == "fusion_share" and r["kind"] == "base"] == base_fusions,
        "card_plan_le_seen": all(r["numerator"] <= r["denominator"] for r in out if r["metric"] == "card_usage"),
        "fusion_sum_eq_total": sum(r["numerator"] for r in out if r["metric"] == "fusion_share") == c["fusion_total"],
        "fusion_turns_le_turns": c["turns_with_fusion"] <= c["turns_submitted"],
        "strategy_changed_le_valid": c["changed"] <= c["valid"],
        "combo_sum_eq_complete": sum(r["numerator"] for r in out if r["metric"] == "relic_combo") == rs["complete"],
        "rates_recomputable": all(r["rate"] == rate(r["numerator"], r["denominator"]) for r in out
                                  if r["numerator"] is not None and r["metric"] != "battle_turns"),
        "rates_in_0_1": all(r["rate"] is None or 0.0 <= r["rate"] <= 1.0 for r in out),
        "turns_submitted_eq_run_turns": c["turns_submitted"] == turn_sum,
        "no_state_mutation": extra["state_mutations"] == 0,
        "no_recompute_mismatch": extra["recompute_mismatch"] == 0,
        "all_rows_have_metrics": extra["rows_without_metrics"] == 0,
    }
    cross = None
    if turns is not None:
        t = new_counters(card_ids)
        for row in turns:
            count_turn(t, row)
        keys = ["hand_seen", "plan_cards", "fusion_recipes", "fusion_total", "turns_submitted",
                "turns_with_fusion", "guard_slots", "empty_slots"]
        if has_strategy:
            keys += ["valid", "changed", "skipped"]
        diff = [k for k in keys if t[k] != c[k]]
        cross = {"turn_records": len(turns), "compared": keys, "diff": diff, "ok": not diff}
        checks["turn_log_recount_matches"] = not diff
    return out, {"runs": n, "checks": checks, "turn_log_crosscheck": cross,
                 "state_mutations": extra["state_mutations"], "recompute_mismatch": extra["recompute_mismatch"]}


def rows_to_csv_text(rows):
    buf = io.StringIO()
    w = csv.writer(buf, lineterminator="\n")
    w.writerow(CSV_COLUMNS)
    for r in rows:
        w.writerow(["" if r[k] is None else (repr(r[k]) if isinstance(r[k], float) else r[k]) for k in CSV_COLUMNS])
    return buf.getvalue()


def csv_text_to_rows(text):
    out = []
    for r in csv.DictReader(io.StringIO(text)):
        row = {}
        for k in CSV_COLUMNS:
            v = r[k]
            if k in ("numerator", "denominator"):
                row[k] = int(v) if v != "" else None
            elif k in ("rate", "mean"):
                row[k] = float(v) if v != "" else None
            else:
                row[k] = v
        out.append(row)
    return out


# ---------------------------------------------------------------- A 회귀 비교

def baseline_check(new_rows, base_rows, policies, seeds, base_missing_reason=None):
    """변형 A 의 (정책, 시드) 를 키로 outcome·turns 를 행 단위로 비교.
    ok: True = 전부 일치, False = 실제 불일치(값 차이·중복·새 실행 누락), None = 원기록이 없거나 필드 확인 불가."""
    res = {"task": "P0-02", "variant": "A", "compared_fields": ["outcome", "turns"], "key": ["policy", "seed"],
           "policies": list(policies), "seed_from": min(seeds) if seeds else None, "seed_to_inclusive": max(seeds) if seeds else None,
           "expected_keys": len(policies) * len(seeds)}
    if base_missing_reason:
        res.update({"ok": None, "reason": base_missing_reason})
        return res

    def index(rows, label):
        idx, dup, bad = {}, [], 0
        for r in rows:
            if r.get("variant", "A") != "A":
                continue
            if any(k not in r for k in ("policy", "seed", "outcome", "turns")):
                bad += 1
                continue
            key = (str(r["policy"]), int(r["seed"]))
            if key in idx:
                dup.append({"policy": key[0], "seed": key[1], "side": label})
            else:
                idx[key] = r
        return idx, dup, bad

    new_idx, new_dup, new_bad = index(new_rows, "new")
    base_idx, base_dup, base_bad = index(base_rows, "baseline")
    expected = [(p, s) for p in policies for s in seeds]
    missing_base = [{"policy": p, "seed": s} for (p, s) in expected if (p, s) not in base_idx]
    missing_new = [{"policy": p, "seed": s} for (p, s) in expected if (p, s) not in new_idx]
    mismatches, other_diffs, matched = [], [], 0
    ignore = {"ms", "p0_02"}
    for key in expected:
        if key not in base_idx or key not in new_idx:
            continue
        b, n = base_idx[key], new_idx[key]
        bad_fields = [f for f in ("outcome", "turns") if b[f] != n[f]]
        if bad_fields:
            for f in bad_fields:
                mismatches.append({"policy": key[0], "seed": key[1], "field": f, "baseline": b[f], "new": n[f]})
        else:
            matched += 1
        od = sorted(f for f in (set(b) | set(n)) - ignore - {"outcome", "turns"} if b.get(f) != n.get(f))
        if od:
            other_diffs.append({"policy": key[0], "seed": key[1], "fields": od})
    res.update({
        "baseline_rows_A": len(base_idx), "new_rows_A": len(new_idx),
        "matched": matched, "mismatch_count": len(mismatches), "mismatches": mismatches,
        "missing_in_baseline": missing_base, "missing_in_new": missing_new,
        "duplicates": base_dup + new_dup, "duplicate_count": len(base_dup) + len(new_dup),
        "rows_with_unreadable_fields": {"baseline": base_bad, "new": new_bad},
        "other_field_diffs_info": {"note": "outcome·turns 외 필드(ms, p0_02 제외) 차이. 판정에는 쓰지 않는 참고 값.",
                                   "count": len(other_diffs), "rows": other_diffs},
    })
    if mismatches or new_dup or base_dup or missing_new:
        res["ok"] = False
        res["reason"] = "실제 불일치: 값 차이 %d, 중복 %d, 새 실행 누락 %d" % (len(mismatches), len(base_dup) + len(new_dup), len(missing_new))
    elif missing_base or base_bad:
        res["ok"] = None
        res["reason"] = "원기록 누락 %d, 필드 확인 불가 %d — 확인할 수 없음" % (len(missing_base), base_bad)
    else:
        res["ok"] = matched == len(expected)
        res["reason"] = "키 %d개 전부 outcome·turns 일치" % matched
    return res


# ---------------------------------------------------------------- 파일 입출력

def load_input(input_dir):
    groups = {}
    issues = []
    for path in sorted(glob.glob(os.path.join(input_dir, "*.jsonl"))):
        name = os.path.basename(path)
        if name.endswith(".turns.jsonl"):
            continue
        stem = path[:-len(".jsonl")]
        rows = read_jsonl(path)
        meta = {}
        if os.path.exists(stem + ".meta.json"):
            with open(stem + ".meta.json", encoding="utf-8-sig") as f:
                meta = json.load(f)
        else:
            issues.append("meta 없음: " + name)
        turns = read_jsonl(stem + ".turns.jsonl") if os.path.exists(stem + ".turns.jsonl") else None
        for r in rows:
            key = (str(r.get("variant")), str(r.get("policy")))
            g = groups.setdefault(key, {"rows": [], "meta": meta, "turns": None, "files": [], "dups": []})
            if name not in g["files"]:
                g["files"].append(name)
            if any(int(x["seed"]) == int(r["seed"]) for x in g["rows"]):
                g["dups"].append(int(r["seed"]))
                continue
            g["rows"].append(r)
        if turns is not None:
            for t in turns:
                key = (str(t.get("variant")), str(t.get("policy")))
                if key in groups:
                    if groups[key]["turns"] is None:
                        groups[key]["turns"] = []
                    groups[key]["turns"].append(t)
    return groups, issues


def load_baseline(base_dir):
    if not os.path.isdir(base_dir):
        return [], "기준 폴더 없음: " + base_dir
    files = sorted(glob.glob(os.path.join(base_dir, "A__*.jsonl")))
    if not files:
        return [], "기준 폴더에 A__*.jsonl 원기록 없음: " + base_dir
    rows = []
    for p in files:
        rows.extend(read_jsonl(p))
    return rows, None


def parse_seeds(text):
    a, b = text.split("-")
    return list(range(int(a), int(b) + 1))


def main(argv=None):
    ap = argparse.ArgumentParser(description="P0-02 시뮬 지표 집계")
    ap.add_argument("--input")
    ap.add_argument("--baseline")
    ap.add_argument("--out")
    ap.add_argument("--seeds", default="0-59", help="A 회귀 비교의 기대 시드 범위 (양끝 포함)")
    ap.add_argument("--policies", default=",".join(POLICY_ORDER))
    ap.add_argument("--self-test", action="store_true")
    a = ap.parse_args(argv)
    if a.self_test:
        return self_test()
    if not (a.input and a.baseline and a.out):
        ap.error("--input, --baseline, --out 이 필요합니다")
    groups, issues = load_input(a.input)
    if not groups:
        print("입력 없음: " + a.input)
        return 2
    keys = sorted(groups, key=lambda k: (order_key(k[0], VARIANT_ORDER), order_key(k[1], POLICY_ORDER)))
    all_rows, group_info = [], []
    for (variant, policy) in keys:
        g = groups[(variant, policy)]
        a_rows = groups[("A", policy)]["rows"] if (variant != "A" and ("A", policy) in groups) else None
        rows, info = aggregate_group(variant, policy, g["rows"], g["meta"], g["turns"], a_rows)
        info.update({"variant": variant, "policy": policy, "files": g["files"], "duplicate_seeds": g["dups"],
                     "seeds": [min(int(r["seed"]) for r in g["rows"]), max(int(r["seed"]) for r in g["rows"])]})
        info["checks"]["no_duplicate_seeds"] = not g["dups"]
        all_rows.extend(rows)
        group_info.append(info)
    csv_text = rows_to_csv_text(all_rows)
    csv_matches_json = csv_text_to_rows(csv_text) == all_rows
    checks_ok = csv_matches_json and all(all(i["checks"].values()) for i in group_info)

    policies = [p for p in a.policies.split(",") if p]
    new_a = [r for (v, _p) in keys if v == "A" for r in groups[(v, _p)]["rows"]]
    # 중복 시드는 load_input 에서 걸러지므로 A 의 중복은 따로 다시 넣어 검출되게 한다
    for (v, p) in keys:
        if v == "A":
            for sd in groups[(v, p)]["dups"]:
                new_a.append(next(r for r in groups[(v, p)]["rows"] if int(r["seed"]) == sd))
    base_rows, missing_reason = load_baseline(a.baseline)
    bc = baseline_check(new_a, base_rows, policies, parse_seeds(a.seeds), missing_reason)
    bc["baseline_dir"] = a.baseline.replace("\\", "/")
    bc["input_dir"] = a.input.replace("\\", "/")

    doc = {
        "task": "P0-02",
        "note": "자동 정책(simple/greedy/survival)의 선택을 센 값이다. 사람의 선택·재미의 근거가 아니다. "
                "자동 정책은 보상에서 항상 첫 번째 후보를 고른다(유물 조합 다양성의 한계).",
        "input_dir": a.input.replace("\\", "/"),
        "definitions": {
            "card_usage": "numerator = 카드 id 가 제출 계획(CARD 슬롯)에 들어간 장수, denominator = 그 id 가 제출 직전 최종 손패에 나온 장수. 같은 id 두 장·융합 재료 두 장은 각각 센다. 기본 방어·빈 슬롯 제외. 발동 전에 전투가 끝난 카드도 포함.",
            "fusion_share": "numerator = 레시피 제출 횟수, denominator = 그 변형×정책의 전체 제출 융합 횟수. kind=base 는 기존 6종, kind=experiment 는 실험 레시피(분모에 포함).",
            "fusion_turn_share": "numerator = 융합이 1개 이상인 제출 턴 수, denominator = 전체 제출 턴 수.",
            "strategy_change": "단일 턴 대조 실험. numerator = 현재 적과 대조 적에서 정책이 고른 계획 서명이 다른 비교 수, denominator = 유효 비교 수. 탐색을 쓰지 않는 정책은 numerator/denominator/rate 가 null 이고 kind 에 사유.",
            "strategy_skipped": "평가하지 못한 비교 수(사유별) / 시도한 비교 수(유효 + 불가).",
            "relic_diversity": "전체 회차 결과. numerator = 종료 시 relic_ids 를 정렬한 고유 조합 수(빈 조합 포함), denominator = 비교 가능한 종료 회차 수(outcome 이 victory/defeat 이고 relic_ids 가 있는 회차).",
            "relic_combo": "조합별 회차 수 / 비교 가능한 종료 회차 수.",
            "relic_hold": "그 유물을 가진 채 끝난 회차 수 / 비교 가능한 종료 회차 수 (원자료에 보상 후보·선택 기록은 없어 보유 결과만 집계).",
            "end_sample": "kind=complete: 승/패 종료 회차 수, kind=incomplete: 타임아웃 등 미완료 회차 수. denominator = 전체 회차 수.",
            "win_rate": "승리 회차 수 / 전체 회차 수 (미완료 회차도 분모에 포함, 기존 요약과 같은 정의).",
            "battle_turns": "numerator = 회차 행의 turns(전투에서 실행한 턴 수) 합, denominator = 회차 수, mean = 평균. 비율이 아니므로 rate 는 비운다.",
            "same_seed_vs_A": "같은 정책·같은 시드에서 A 는 패배(또는 미완료)인데 변형은 승리(loss_to_win), 그 반대(win_to_loss)인 시드 수 / 양쪽에 다 있는 시드 수.",
        },
        "zero_denominator": "분모가 0 이면 rate 는 JSON null, CSV 빈칸",
        "reward_choice_info": {"available": False, "reason": "회차 원자료(JSONL)에 보상 후보·선택 필드가 없다. relic_ids(종료 시 보유)만 있어 relic_hold 로 집계."},
        "columns": CSV_COLUMNS,
        "groups": group_info,
        "csv_matches_json": csv_matches_json,
        "checks_ok": checks_ok,
        "input_issues": issues,
        "rows": all_rows,
    }
    os.makedirs(a.out, exist_ok=True)
    with open(os.path.join(a.out, "metrics.csv"), "w", encoding="utf-8", newline="") as f:
        f.write(csv_text)
    with open(os.path.join(a.out, "metrics.json"), "w", encoding="utf-8", newline="\n") as f:
        json.dump(doc, f, ensure_ascii=False, indent=1)
        f.write("\n")
    with open(os.path.join(a.out, "baseline_check.json"), "w", encoding="utf-8", newline="\n") as f:
        json.dump(bc, f, ensure_ascii=False, indent=1)
        f.write("\n")
    print("groups=%d rows=%d checks_ok=%s csv_matches_json=%s" % (len(keys), len(all_rows), checks_ok, csv_matches_json))
    print("baseline ok=%s expected=%s matched=%s mismatch=%s missing_base=%s missing_new=%s dup=%s" % (
        bc["ok"], bc["expected_keys"], bc.get("matched"), bc.get("mismatch_count"),
        len(bc.get("missing_in_baseline", [])), len(bc.get("missing_in_new", [])), bc.get("duplicate_count")))
    if bc["ok"] is None:
        print("baseline 확인 불가: " + str(bc.get("reason")))
    for i in group_info:
        bad = [k for k, v in i["checks"].items() if not v]
        if bad:
            print("검산 실패 %s/%s: %s" % (i["variant"], i["policy"], ",".join(bad)))
    return 1 if (bc["ok"] is False or not checks_ok) else 0


# ---------------------------------------------------------------- 자체 검사 (파일을 만들지 않는다)

def self_test():
    passed, failed = [0], [0]

    def check(ok, msg):
        if ok:
            passed[0] += 1
        else:
            failed[0] += 1
            print("FAIL: " + msg)

    cards = ["fireball", "flare", "gust", "wall", "heal", "erosion", "never_dealt"]
    base_f = ["fire_fire", "fire_wind", "wind_fire"]
    meta = {"card_ids": cards, "base_fusion_ids": base_f}

    def plan(slots, fusions=()):
        return {"s": [list(s) for s in slots], "f": [list(f) for f in fusions]}

    # 1) 중복 카드 + 융합 재료 두 장은 각각 센다. 기본 방어·빈 슬롯은 카드 건수에서 제외
    t1 = {"hand": ["flare", "flare", "gust", "wall", "heal", "erosion"],
          "plan": plan([("c", 0, "flare"), ("c", 1, "flare"), ("g",), ("e",)], [(0, "fire_fire")]),
          "contrast_plan": plan([("c", 1, "flare"), ("c", 0, "flare"), ("g",), ("e",)], [(0, "fire_fire")]), "skip": ""}
    c = count_turn(new_counters(cards), t1)
    check(c["hand_seen"]["flare"] == 2 and c["plan_cards"]["flare"] == 2, "같은 id 두 장(융합 재료)은 각각 2건")
    check(sum(c["plan_cards"].values()) == 2 and c["guard_slots"] == 1 and c["empty_slots"] == 1, "기본 방어·빈 슬롯은 카드 건수에서 제외")
    check(c["fusion_total"] == 1 and c["fusion_recipes"] == {"fire_fire": 1} and c["turns_with_fusion"] == 1, "융합은 시작 슬롯당 1회")
    # 4) 같은 id 카드의 손패 인덱스만 바뀐 계획은 같은 계획
    check(c["valid"] == 1 and c["changed"] == 0, "동일 id 인덱스 교환 = 동일 계획 (변경 0)")
    check(plan_signature(t1["plan"]) == plan_signature(t1["contrast_plan"]), "서명에 손패 인덱스가 들어가지 않음")
    # 5) 융합만 다른 계획은 다른 계획
    p_a = plan([("c", 0, "fireball"), ("c", 2, "gust"), ("g",), ("g",)], [(0, "fire_wind")])
    p_b = plan([("c", 0, "fireball"), ("c", 2, "gust"), ("g",), ("g",)], [])
    check(plan_signature(p_a) != plan_signature(p_b), "융합 유무만 다른 계획은 다름")
    p_c = plan([("c", 2, "gust"), ("c", 0, "fireball"), ("g",), ("g",)], [(0, "wind_fire")])
    check(plan_signature(p_a) != plan_signature(p_c), "슬롯 순서·레시피가 다른 계획은 다름")
    check(plan_signature(plan([("g",), ("e",)])) != plan_signature(plan([("e",), ("g",)])), "기본 방어와 빈 슬롯은 구분")
    t2 = {"hand": ["fireball", "wall", "gust", "heal", "heal", "wall"], "plan": p_a, "contrast_plan": p_b, "skip": ""}
    t3 = {"hand": ["fireball", "wall", "gust", "heal", "heal", "wall"], "plan": p_b, "contrast_plan": None, "skip": "no_contrast_enemy"}
    c = new_counters(cards)
    for t in (t1, t2, t3):
        count_turn(c, t)
    check((c["valid"], c["changed"], c["skipped"]) == (2, 1, {"no_contrast_enemy": 1}), "전략 비교: 유효 2, 변경 1, 불가 1")

    # 회차 행 (카운터는 위 턴에서 그대로 가져온다)
    def run(seed, outcome, relic_ids, turns, counters, strategy=True):
        m = {k: counters[k] for k in ("hand_seen", "plan_cards", "fusion_recipes", "fusion_total",
                                      "turns_submitted", "turns_with_fusion", "guard_slots", "empty_slots")}
        m["state_mutations"] = 0
        if strategy:
            m["strategy"] = {"valid": counters["valid"], "changed": counters["changed"],
                             "skipped": counters["skipped"], "recompute_mismatch": 0}
            m["strategy_reason"] = ""
        else:
            m["strategy"] = None
            m["strategy_reason"] = "policy_without_search"
        r = {"variant": "A", "policy": "greedy", "seed": seed, "outcome": outcome, "turns": turns, "p0_02": m}
        if relic_ids is not None:
            r["relic_ids"] = relic_ids
        return r

    zero = new_counters(cards)
    rows = [run(0, "victory", ["b", "a"], 3, c), run(1, "defeat", ["a", "b"], 0, zero),
            run(2, "defeat", [], 0, zero), run(3, "timeout", None, 0, zero)]
    out, info = aggregate_group("A", "greedy", rows, meta, [t1, t2, t3])
    by = {(r["metric"], r["key"]): r for r in out}
    check(all(info["checks"].values()), "검산 전부 통과: %s" % [k for k, v in info["checks"].items() if not v])
    check(info["turn_log_crosscheck"]["ok"], "턴 기록 재계산 = 회차 카운터")
    # 2) 선택되지 않은 기본 id 의 0건 행
    check(by[("card_usage", "erosion")]["numerator"] == 0 and by[("card_usage", "erosion")]["denominator"] == 1
          and by[("card_usage", "erosion")]["rate"] == 0.0, "미선택 카드는 0/1 = 0.0 행")
    check(by[("fusion_share", "wind_fire")]["numerator"] == 0 and by[("fusion_share", "wind_fire")]["rate"] == 0.0, "미선택 기존 융합은 0건 행")
    check([r["key"] for r in out if r["metric"] == "card_usage"] == cards, "카드 행은 id 목록 전부·같은 순서")
    check([r["key"] for r in out if r["metric"] == "fusion_share"] == base_f, "융합 행은 기존 id 전부·같은 순서")
    check(by[("card_usage", "flare")]["rate"] == 1.0 and by[("card_usage", "wall")]["rate"] == 0.0, "카드 사용률 값")
    check(by[("fusion_share", "fire_fire")]["numerator"] == 1 and by[("fusion_share", "fire_fire")]["denominator"] == 2, "융합 선택률 1/2")
    check(by[("fusion_turn_share", "turns_with_fusion")]["rate"] == rate(2, 3), "융합 턴 비중 2/3")
    check(by[("strategy_change", "changed")]["rate"] == 0.5, "전략 변화율 1/2")
    check(by[("strategy_skipped", "no_contrast_enemy")]["numerator"] == 1 and by[("strategy_skipped", "no_contrast_enemy")]["denominator"] == 3, "평가 불가 1/3")
    # 3) 0분모: 한 번도 배분되지 않은 카드 → null / CSV 빈칸
    check(by[("card_usage", "never_dealt")]["denominator"] == 0 and by[("card_usage", "never_dealt")]["rate"] is None, "0분모는 null")
    text = rows_to_csv_text(out)
    line = [l for l in text.splitlines() if ",card_usage,never_dealt," in l][0]
    check(line == "A,greedy,card_usage,never_dealt,base,0,0,,", "0분모는 CSV 빈칸 ('%s')" % line)
    check(csv_text_to_rows(text) == out, "CSV 와 JSON 행 일치")
    out0, info0 = aggregate_group("A", "simple", [run(0, "defeat", [], 0, zero, strategy=False)], meta, [])
    by0 = {(r["metric"], r["key"]): r for r in out0}
    check(all(by0[("fusion_share", f)]["rate"] is None for f in base_f), "융합 0건이면 선택률 전부 null")
    s0 = by0[("strategy_change", "changed")]
    check(s0["numerator"] is None and s0["rate"] is None and s0["kind"] == "null:policy_without_search", "탐색 없는 정책은 null + 사유")
    check(csv_text_to_rows(rows_to_csv_text(out0)) == out0, "null 행도 CSV 왕복 일치")
    # 실험 레시피는 별도 행 + 분모에 포함
    cx = new_counters(cards)
    count_turn(cx, {"hand": ["heal"], "plan": plan([("c", 0, "heal"), ("c", 1, "heal")], [(0, "water_light")]), "contrast_plan": None, "skip": ""})
    count_turn(cx, t2)
    outx, _ = aggregate_group("C_water_light", "greedy", [run(0, "victory", [], 2, cx)], meta, None)
    fx = [(r["key"], r["kind"], r["numerator"], r["denominator"]) for r in outx if r["metric"] == "fusion_share"]
    check(fx[-1] == ("water_light", "experiment", 1, 2) and sum(f[2] for f in fx) == 2, "실험 레시피는 별도 행, 분모에 포함")
    # 6) 획득 순서가 다른 같은 유물 조합 / 빈 조합 / 미완료
    check(combo_key(["b", "a"]) == combo_key(["a", "b"]) == "a+b", "유물 조합은 순서 무시")
    check(by[("relic_combo", "a+b")]["numerator"] == 2 and by[("relic_combo", EMPTY_COMBO)]["numerator"] == 1, "조합별 회차 수 (빈 조합 포함)")
    d = by[("relic_diversity", "distinct_combos")]
    check((d["numerator"], d["denominator"], d["rate"]) == (2, 3, rate(2, 3)), "다양성 = 고유 2 / 종료 3")
    check(by[("end_sample", "timeout")]["numerator"] == 1 and by[("end_sample", "timeout")]["kind"] == "incomplete", "타임아웃은 미완료로 따로")
    check(by[("end_sample", "victory")]["numerator"] == 1 and by[("end_sample", "defeat")]["numerator"] == 2, "승패별 종료 표본 수")
    check(by[("win_rate", "wins")]["rate"] == 0.25 and by[("battle_turns", "turns_per_run")]["mean"] == 0.75
          and by[("battle_turns", "turns_per_run")]["rate"] is None, "승률 1/4, 평균 턴 3/4 (rate 비움)")
    # 검산이 실제로 잡는지: 카운터를 깨뜨리면 실패해야 한다
    broken = json.loads(json.dumps(rows))
    broken[0]["p0_02"]["fusion_total"] += 1
    _, binfo = aggregate_group("A", "greedy", broken, meta, [t1, t2, t3])
    check(not binfo["checks"]["fusion_sum_eq_total"] and not binfo["checks"]["turn_log_recount_matches"], "융합 합계 불일치를 검산이 검출")
    # 7) A 회귀: 승패·턴 수 불일치, 중복, 누락, 원기록 없음
    base = [{"variant": "A", "policy": "greedy", "seed": s, "outcome": "victory", "turns": 10 + s, "ms": 1} for s in range(3)]
    same = [dict(r, ms=999, p0_02={}) for r in base]
    ok = baseline_check(same, base, ["greedy"], [0, 1, 2])
    check(ok["ok"] is True and ok["matched"] == 3 and ok["expected_keys"] == 3, "동일 기록이면 ok=true (ms·p0_02 무시)")
    bad1 = [dict(r) for r in same]
    bad1[1]["outcome"] = "defeat"
    r1 = baseline_check(bad1, base, ["greedy"], [0, 1, 2])
    check(r1["ok"] is False and r1["mismatches"] == [{"policy": "greedy", "seed": 1, "field": "outcome", "baseline": "victory", "new": "defeat"}], "승패 불일치 검출")
    bad2 = [dict(r) for r in same]
    bad2[2]["turns"] += 1
    r2 = baseline_check(bad2, base, ["greedy"], [0, 1, 2])
    check(r2["ok"] is False and r2["mismatch_count"] == 1 and r2["mismatches"][0]["field"] == "turns" and r2["matched"] == 2, "턴 수 불일치 검출")
    r3 = baseline_check(same + [same[0]], base, ["greedy"], [0, 1, 2])
    check(r3["ok"] is False and r3["duplicate_count"] == 1, "중복 키 검출")
    r4 = baseline_check(same[:2], base, ["greedy"], [0, 1, 2])
    check(r4["ok"] is False and r4["missing_in_new"] == [{"policy": "greedy", "seed": 2}], "새 실행 누락 검출")
    r5 = baseline_check(same, base[:2], ["greedy"], [0, 1, 2])
    check(r5["ok"] is None and r5["missing_in_baseline"] == [{"policy": "greedy", "seed": 2}], "원기록 누락이면 ok=null")
    r6 = baseline_check(same, [], ["greedy"], [0, 1, 2], "기준 폴더 없음")
    check(r6["ok"] is None and r6["reason"] == "기준 폴더 없음", "원기록 폴더가 없으면 ok=null + 사유")
    r7 = baseline_check(same, [{"variant": "A", "policy": "greedy", "seed": s} for s in range(3)], ["greedy"], [0, 1, 2])
    check(r7["ok"] is None, "원기록에 outcome·turns 필드가 없으면 ok=null")
    r8 = baseline_check([dict(r, hp_end=5) for r in same], [dict(r, hp_end=6) for r in base], ["greedy"], [0, 1, 2])
    check(r8["ok"] is True and r8["other_field_diffs_info"]["count"] == 3, "그 밖의 필드 차이는 참고 값으로만 기록")

    print("SELF-TEST: %d passed, %d failed" % (passed[0], failed[0]))
    return 0 if failed[0] == 0 else 1


if __name__ == "__main__":
    for _stream in (sys.stdout, sys.stderr):
        try:
            _stream.reconfigure(errors="replace")
        except Exception:
            pass
    sys.exit(main())
