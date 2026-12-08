#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""P0-06 보상 선택 정책 비교 집계 (Python 표준 라이브러리만 사용. aggregate_sim_p0_02.py 의 집계 함수를 재사용한다).

입력  : --input       tests/sim_exp.gd 를 --metrics=1 --reward-policy=<정책> 으로 돌린 폴더
                        <변형>__<전투 정책>__<보상 정책>__<from>_<to>.jsonl / .meta.json / .turns.jsonl
        --regression  같은 시뮬을 --reward-policy 없이 돌린 폴더 (A__<전투 정책>__<from>_<to>.jsonl). 기존 호출 회귀용
        --baseline    captures/sim_v13 (읽기만 한다)
        --experiments data/experiments.json (읽기만 한다)
출력  : --out 폴더에
        p0_06_metrics.csv / .json     변형 × 전투 정책 × 보상 정책 별 긴 표 (분자·분모·비율·평균)
        p0_06_comparison.csv / .json  전투 정책 × 보상 정책 별 A 값, D_rewards 값, 차이(D_rewards - A)
        p0_06_checks.json             완주·중복·기록 검산·기준 로그 대조·실험 설정 검산 결과
        p0_06_tables.md               보고서용 표 (위 값만으로 만든다)
        --verify 를 붙이면 파일을 쓰지 않고, 원자료에서 다시 만든 내용이 --out 의 기존 파일과 바이트 단위로 같은지만 본다.

지표 (전부 조합별로 정수 분자·분모를 먼저 합산한 뒤 나눈다. 분모 0 이면 JSON null / CSV 빈칸):
  reward_relic_pick  유물 id 를 획득한 화면 수 / 그 id 가 제시된 화면 수
  reward_slot_pick   그 칸을 고른 화면 수 / 그 칸이 존재한 화면 수 (slot_0 = 첫 칸)
     kind = battle_reward : 보상 정책이 적용되는 전투 보상 화면만 (비교 대상)
     kind = all_screens   : 시작 유물·보물(항상 첫 칸) 화면까지 포함
  reward_screen_count 화면 수 합 / 회차 수 (평균, 비율 아님)
  reward_errors      take_reward_relic() 실패 건수 (성공 집계에서 제외된 것) / 회차 수
  relic_diversity    빌드 서명(종료 시 relic_ids 를 id 순으로 정렬) 고유 수 / 승패 종료 회차 수.  relic_combo = 서명별 회차 수
  timeouts           타임아웃 회차 수 / 전체 회차 수 (별도 집계. 빌드 서명 집계에는 들어가지 않는다)
  win_rate, battle_turns(회차당 턴), turns_per_battle(전투당 턴 = 턴 합 / 치른 전투 수)
  card_usage, fusion_share, fusion_turn_share, strategy_change  — P0-02 정의 그대로 (aggregate_sim_p0_02.py)
  sample_size        분모로 쓰인 표본 수 (회차, 승패 종료 회차, 치른 전투, 제출 턴, 전략 유효 비교, 보상 화면)

자동 정책의 선택을 센 값이다. 사람의 선택이나 재미의 근거가 아니다.

종료 코드: 0 = 정상, 1 = 누락·중복·집계 불일치·기준 로그 불일치·(--verify) 재생성 불일치, 2 = 입력 없음/인자 오류.
"""
import argparse
import csv
import glob
import io
import json
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import aggregate_sim_p0_02 as P2  # noqa: E402

VARIANTS = ["A", "D_rewards"]
POLICY_ORDER = P2.POLICY_ORDER
REWARD_ORDER = ["first", "random", "build_fit"]
APPLIED_PHASES = ("reward",)
SCOPES = ("battle_reward", "all_screens")
CSV_COLUMNS = ["variant", "policy", "reward_policy", "metric", "key", "kind", "numerator", "denominator", "rate", "mean"]
CMP_COLUMNS = ["policy", "reward_policy", "metric", "key", "kind",
               "a_numerator", "a_denominator", "a_rate", "a_mean",
               "d_numerator", "d_denominator", "d_rate", "d_mean", "diff", "diff_basis"]
INT_COLS = {"numerator", "denominator", "a_numerator", "a_denominator", "d_numerator", "d_denominator"}
FLOAT_COLS = {"rate", "mean", "a_rate", "a_mean", "d_rate", "d_mean", "diff"}
# 기준 대조·first 대조에서 게임 결과가 아닌 필드
EXTRA_FIELDS = {"ms", "p0_06", "reward_policy"}
OUT_FILES = ["p0_06_metrics.csv", "p0_06_metrics.json", "p0_06_comparison.csv", "p0_06_comparison.json",
             "p0_06_checks.json", "p0_06_tables.md"]
TOP_SIGNATURES = 3


# ---------------------------------------------------------------- 공통

def to_csv(rows, columns):
    buf = io.StringIO()
    w = csv.writer(buf, lineterminator="\n")
    w.writerow(columns)
    for r in rows:
        w.writerow(["" if r[k] is None else (repr(r[k]) if isinstance(r[k], float) else r[k]) for k in columns])
    return buf.getvalue()


def from_csv(text, columns):
    out = []
    for r in csv.DictReader(io.StringIO(text)):
        row = {}
        for k in columns:
            v = r[k]
            if k in INT_COLS:
                row[k] = int(v) if v != "" else None
            elif k in FLOAT_COLS:
                row[k] = float(v) if v != "" else None
            else:
                row[k] = v
        out.append(row)
    return out


def dump_json(doc):
    return json.dumps(doc, ensure_ascii=False, indent=1) + "\n"


def combo_order(key):
    v, p, rp = key
    return (P2.order_key(p, POLICY_ORDER), P2.order_key(rp, REWARD_ORDER), P2.order_key(v, VARIANTS))


# ---------------------------------------------------------------- 입력

def load_raw(input_dir):
    """{(변형, 전투 정책, 보상 정책): {"rows", "meta", "turns", "files", "dups"}} 와 입력 문제 목록."""
    groups, issues = {}, []
    for path in sorted(glob.glob(os.path.join(input_dir, "*.jsonl"))):
        name = os.path.basename(path)
        if name.endswith(".turns.jsonl"):
            continue
        stem = path[:-len(".jsonl")]
        rows = P2.read_jsonl(path)
        meta = None
        if os.path.exists(stem + ".meta.json"):
            with open(stem + ".meta.json", encoding="utf-8-sig") as f:
                meta = json.load(f)
        else:
            issues.append("meta 없음: " + name)
        turns = P2.read_jsonl(stem + ".turns.jsonl") if os.path.exists(stem + ".turns.jsonl") else None
        if turns is None:
            issues.append("turns 없음: " + name)
        keys_here = set()
        for r in rows:
            if "reward_policy" not in r:
                issues.append("reward_policy 없는 행: %s seed=%s" % (name, r.get("seed")))
                continue
            key = (str(r.get("variant")), str(r.get("policy")), str(r["reward_policy"]))
            keys_here.add(key)
            g = groups.setdefault(key, {"rows": [], "meta": meta or {}, "turns": None, "files": [], "dups": []})
            if name not in g["files"]:
                g["files"].append(name)
            if any(int(x["seed"]) == int(r["seed"]) for x in g["rows"]):
                g["dups"].append(int(r["seed"]))
                continue
            g["rows"].append(r)
        if len(keys_here) > 1:
            issues.append("한 파일에 여러 조합: " + name)
        if turns is not None and len(keys_here) == 1:
            g = groups[next(iter(keys_here))]
            g["turns"] = (g["turns"] or []) + turns
    return groups, issues


def load_plain(dir_path, variant):
    """--reward-policy 없이 만든 <변형>__<정책>__<from>_<to>.jsonl 행 (이름이 3토막인 파일만)."""
    rows = []
    if not dir_path or not os.path.isdir(dir_path):
        return rows, "폴더 없음: %s" % dir_path
    files = [p for p in sorted(glob.glob(os.path.join(dir_path, glob.escape(variant) + "__*.jsonl")))
             if not p.endswith(".turns.jsonl") and len(os.path.basename(p)[:-len(".jsonl")].split("__")) == 3]
    if not files:
        return rows, "%s__<정책>__<범위>.jsonl 없음: %s" % (variant, dir_path)
    for p in files:
        rows.extend(P2.read_jsonl(p))
    return rows, None


# ---------------------------------------------------------------- 보상 기록 집계·검산

def reward_stats(rows, reward_policy):
    """회차 행의 p0_06.screens 를 화면 단위로 센다. 반환 (범위별 카운터, 오류 건수, 기록 문제 목록)."""
    st = {sc: {"screens": 0, "offered": {}, "taken": {}, "slot_exist": {}, "slot_pick": {}} for sc in SCOPES}
    problems, errors = [], 0
    for r in rows:
        seed = r.get("seed")
        p6 = r.get("p0_06")
        if not isinstance(p6, dict) or not isinstance(p6.get("screens"), list):
            problems.append({"seed": seed, "problem": "p0_06 기록 없음"})
            continue
        errors += len(p6.get("errors", []))
        held = r.get("relic_ids") if isinstance(r.get("relic_ids"), list) else None
        recount = {"offered": {}, "taken": {}, "screens": 0}
        for i, s in enumerate(p6["screens"]):
            offered, taken, slot = s.get("offered"), s.get("taken"), s.get("slot")
            where = {"seed": seed, "screen": i}
            if not isinstance(offered, list) or not offered or not isinstance(slot, int):
                problems.append(dict(where, problem="화면 기록 형식 오류"))
                continue
            if len(set(offered)) != len(offered):
                problems.append(dict(where, problem="제시 후보 중복"))
            if taken not in offered:
                problems.append(dict(where, problem="획득 id 가 제시 후보에 없음", taken=taken))
                continue
            if slot < 0 or slot >= len(offered) or offered[slot] != taken:
                problems.append(dict(where, problem="칸 번호와 획득 id 불일치", slot=slot, taken=taken))
                continue
            applied = s.get("phase") in APPLIED_PHASES
            if bool(s.get("applied")) != applied:
                problems.append(dict(where, problem="적용 범위 표기 불일치", phase=s.get("phase")))
            if slot != 0 and (not applied or reward_policy == "first"):
                problems.append(dict(where, problem="첫 칸이어야 하는 화면에서 다른 칸 선택", slot=slot))
            if held is not None and taken not in held:
                problems.append(dict(where, problem="획득 id 가 종료 시 보유 목록에 없음", taken=taken))
            recount["screens"] += 1
            recount["taken"][taken] = recount["taken"].get(taken, 0) + 1
            for rid in offered:
                recount["offered"][rid] = recount["offered"].get(rid, 0) + 1
            for sc in (SCOPES if applied else ("all_screens",)):
                c = st[sc]
                c["screens"] += 1
                c["taken"][taken] = c["taken"].get(taken, 0) + 1
                c["slot_pick"][slot] = c["slot_pick"].get(slot, 0) + 1
                for k, rid in enumerate(offered):
                    c["offered"][rid] = c["offered"].get(rid, 0) + 1
                    c["slot_exist"][k] = c["slot_exist"].get(k, 0) + 1
        p4 = r.get("p0_04")
        if isinstance(p4, dict) and not p6.get("errors"):
            if (recount["screens"] != int(p4.get("reward_screens", -1)) or recount["offered"] != p4.get("reward_offered")
                    or recount["taken"] != p4.get("reward_taken")):
                problems.append({"seed": seed, "problem": "p0_06 화면 기록과 p0_04 카운터 불일치"})
    return st, errors, problems


def battles_fought(row):
    return int(row.get("battles", 0)) + (0 if row.get("outcome") == "victory" else 1)


def aggregate_combo(key, g, a_rows, max_slots):
    """한 조합의 행 목록과 검산 결과."""
    variant, policy, rp = key
    rows = g["rows"]
    meta = g["meta"]
    base_rows, info = P2.aggregate_group(variant, policy, rows, meta, g["turns"], a_rows)
    out = []

    def add(metric, k, kind, num, den, mean=None, with_rate=True):
        out.append({"variant": variant, "policy": policy, "reward_policy": rp, "metric": metric, "key": str(k), "kind": kind,
                    "numerator": num, "denominator": den,
                    "rate": P2.rate(num, den) if (with_rate and num is not None and den is not None) else None, "mean": mean})

    n = len(rows)
    by = {}
    for r in base_rows:
        by.setdefault(r["metric"], []).append(r)

    def carry(metric):
        for r in by.get(metric, []):
            out.append({"variant": variant, "policy": policy, "reward_policy": rp, "metric": r["metric"], "key": r["key"],
                        "kind": r["kind"], "numerator": r["numerator"], "denominator": r["denominator"],
                        "rate": r["rate"], "mean": r["mean"]})

    # 1) 회차 결과
    carry("win_rate")
    carry("timeouts")
    carry("end_sample")
    carry("battle_turns")
    turn_sum = sum(int(r.get("turns", 0)) for r in rows)
    fought = sum(battles_fought(r) for r in rows)
    add("turns_per_battle", "turns_per_battle", "mean_not_rate", turn_sum, fought,
        mean=(round(turn_sum / fought, P2.RATE_DIGITS) if fought else None), with_rate=False)
    carry("same_seed_vs_A")
    # 2) 보상 선택률
    st, errors, problems = reward_stats(rows, rp)
    relic_ids = list(meta.get("relic_ids") or [])
    for sc in SCOPES:
        c = st[sc]
        add("reward_screen_count", "screens_per_run", sc + "_mean_not_rate", c["screens"], n,
            mean=(round(c["screens"] / n, P2.RATE_DIGITS) if n else None), with_rate=False)
        for k in range(max_slots):
            add("reward_slot_pick", "slot_%d" % k, sc, c["slot_pick"].get(k, 0), c["slot_exist"].get(k, 0))
        seen = set(c["offered"]) | set(c["taken"])
        for rid in relic_ids + sorted(seen - set(relic_ids)):
            add("reward_relic_pick", rid, sc, c["taken"].get(rid, 0), c["offered"].get(rid, 0))
    add("reward_errors", "take_failed_or_bad_slot", "count_not_rate", errors, n, with_rate=False)
    # 3) 빌드 서명
    carry("relic_diversity")
    carry("relic_diversity_by_outcome")
    carry("relic_combo")
    carry("relic_hold")
    # 4) P0-02 지표
    for metric in ("card_usage", "fusion_share", "fusion_turn_share", "strategy_change", "strategy_skipped"):
        carry(metric)
    # 5) 분모(표본 수)
    def first(metric, k=None):
        for r in by.get(metric, []):
            if k is None or r["key"] == k:
                return r
        return None

    complete = first("relic_diversity")["denominator"]
    turns_sub = first("fusion_turn_share")["denominator"]
    sc_row = first("strategy_change")
    for k, v in (("runs", n), ("complete_runs_victory_or_defeat", complete),
                 ("timeout_runs", sum(1 for r in rows if r.get("outcome") == "timeout")),
                 ("battles_fought", fought), ("turns_submitted", turns_sub),
                 ("strategy_valid_comparisons", sc_row["denominator"] if sc_row else None),
                 ("reward_screens_battle_reward", st["battle_reward"]["screens"]),
                 ("reward_screens_all", st["all_screens"]["screens"])):
        add("sample_size", k, "count_not_rate", v, None, with_rate=False)

    # --- 검산
    checks = dict(info["checks"])
    checks["p0_06_records_valid"] = not problems
    for sc in SCOPES:
        c = st[sc]
        checks["slot_picks_sum_eq_screens_" + sc] = sum(c["slot_pick"].values()) == c["screens"]
        checks["relic_taken_sum_eq_screens_" + sc] = sum(c["taken"].values()) == c["screens"]
        checks["slot0_exists_on_every_screen_" + sc] = c["slot_exist"].get(0, 0) == c["screens"]
        checks["slot_pick_le_exist_" + sc] = all(c["slot_pick"].get(k, 0) <= c["slot_exist"].get(k, 0) for k in c["slot_pick"])
        checks["relic_taken_le_offered_" + sc] = all(c["taken"][k] <= c["offered"].get(k, 0) for k in c["taken"])
        checks["slots_within_table_" + sc] = all(k < max_slots for k in c["slot_exist"])
    if g["turns"] is not None:
        t_battles = len({(int(t["seed"]), int(t["battle"])) for t in g["turns"]})
        checks["battles_fought_eq_turn_log"] = t_battles == fought
    checks["turn_log_present"] = g["turns"] is not None
    checks["rates_recomputable_p0_06"] = all(r["rate"] == P2.rate(r["numerator"], r["denominator"]) for r in out
                                             if r["rate"] is not None)
    checks["rates_in_0_1_p0_06"] = all(r["rate"] is None or 0.0 <= r["rate"] <= 1.0 for r in out)
    combos = [r for r in out if r["metric"] == "relic_combo"]
    checks["signature_freq_sum_eq_complete"] = sum(r["numerator"] for r in combos) == complete
    checks["signature_count_eq_distinct"] = len(combos) == first("relic_diversity")["numerator"]
    checks["complete_plus_incomplete_eq_runs"] = sum(r["numerator"] for r in out if r["metric"] == "end_sample") == n
    return out, {"variant": variant, "policy": policy, "reward_policy": rp, "runs": n, "files": g["files"],
                 "duplicate_seeds": g["dups"], "checks": checks, "record_problems": problems, "reward_errors": errors,
                 "turn_log_crosscheck": info["turn_log_crosscheck"]}


# ---------------------------------------------------------------- 대조

def exact_compare(label, new_rows, ref_rows, policies, seeds, ignore, ref_missing=None):
    """(정책, 시드) 키로 ref 의 모든 필드(ignore 제외)가 new 와 같은지. ok: True/False/None(대조할 원기록 없음)."""
    res = {"label": label, "key": ["policy", "seed"], "expected_keys": len(policies) * len(seeds), "ignored_fields": sorted(ignore)}
    if ref_missing:
        res.update({"ok": None, "reason": ref_missing})
        return res

    def index(rows):
        idx, dup = {}, []
        for r in rows:
            k = (str(r.get("policy")), int(r["seed"]))
            if k in idx:
                dup.append({"policy": k[0], "seed": k[1]})
            else:
                idx[k] = r
        return idx, dup

    ni, nd = index(new_rows)
    ri, rd = index(ref_rows)
    expected = [(p, s) for p in policies for s in seeds]
    miss_new = [{"policy": p, "seed": s} for (p, s) in expected if (p, s) not in ni]
    miss_ref = [{"policy": p, "seed": s} for (p, s) in expected if (p, s) not in ri]
    mism, matched, fields = [], 0, set()
    for k in expected:
        if k not in ni or k not in ri:
            continue
        cmp_fields = set(ri[k]) - ignore
        fields |= cmp_fields
        bad = sorted(f for f in cmp_fields if f not in ni[k] or ni[k][f] != ri[k][f])
        if bad:
            mism.append({"policy": k[0], "seed": k[1], "fields": bad})
        else:
            matched += 1
    res.update({"matched": matched, "mismatch_count": len(mism), "mismatches": mism, "compared_fields": sorted(fields),
                "compared_field_count": len(fields), "missing_in_new": miss_new, "missing_in_reference": miss_ref,
                "duplicates_new": nd, "duplicates_reference": rd})
    if mism or nd or rd or miss_new:
        res["ok"] = False
        res["reason"] = "실제 불일치: 값 차이 %d행, 중복 %d, 새 실행 누락 %d" % (len(mism), len(nd) + len(rd), len(miss_new))
    elif miss_ref:
        res["ok"] = None
        res["reason"] = "원기록 누락 %d — 확인할 수 없음" % len(miss_ref)
    else:
        res["ok"] = matched == len(expected)
        res["reason"] = "키 %d개 전부, 원기록 필드 %d개 일치" % (matched, len(fields))
    return res


def experiments_check(groups, exp_json, policies, rps):
    """default.growth_rewards = false, A = 기본값, A 와 D_rewards 의 유효 설정 차이 = growth_rewards 하나 (실행 meta 로 검산)."""
    res = {"default_growth_rewards": None, "pairs": [], "ok": None}
    if exp_json is None:
        res["reason"] = "experiments.json 을 읽지 못함"
        return res
    default = exp_json.get("default", {})
    res["default_growth_rewards"] = default.get("growth_rewards")
    ok = default.get("growth_rewards") is False
    gr = exp_json.get("growth_rewards", {})
    want_cfg = {"groups": gr.get("groups"), "survival": gr.get("survival"), "low_hp_ratio": gr.get("low_hp_ratio")}
    for p in policies:
        for rp in rps:
            ma = groups.get(("A", p, rp), {}).get("meta") or {}
            md = groups.get(("D_rewards", p, rp), {}).get("meta") or {}
            ea, ed = ma.get("experiments"), md.get("experiments")
            item = {"policy": p, "reward_policy": rp}
            if not isinstance(ea, dict) or not isinstance(ed, dict):
                item.update({"ok": False, "reason": "meta 에 experiments 없음"})
            else:
                diff = sorted(k for k in set(ea) | set(ed) if ea.get(k) != ed.get(k))
                item["diff_keys"] = diff
                item["a_equals_default"] = all(ea.get(k) == default.get(k) for k in set(ea) | set(default))
                item["d_growth_rewards"] = ed.get("growth_rewards")
                item["meta_reward_policy_ok"] = ma.get("reward_policy") == rp and md.get("reward_policy") == rp
                item["meta_range_ok"] = all((m.get("variant"), m.get("policy")) == (v, p) for v, m in (("A", ma), ("D_rewards", md)))
                item["build_fit_config_same"] = ma.get("build_fit_config") == md.get("build_fit_config") == want_cfg
                item["scope_ok"] = all((m.get("reward_policy_scope") or {}).get("applied_phases") == list(APPLIED_PHASES) for m in (ma, md))
                item["ok"] = (diff == ["growth_rewards"] and item["a_equals_default"] and ed.get("growth_rewards") is True
                              and item["meta_reward_policy_ok"] and item["meta_range_ok"] and item["build_fit_config_same"] and item["scope_ok"])
            ok = ok and item["ok"]
            res["pairs"].append(item)
    res["ok"] = bool(ok)
    return res


# ---------------------------------------------------------------- 비교표 (A 대 D_rewards)

def row_value(r):
    if r is None:
        return None, ""
    if r["rate"] is not None:
        return r["rate"], "rate"
    if r["mean"] is not None:
        return r["mean"], "mean"
    if r["kind"].endswith("count_not_rate") and r["numerator"] is not None:
        return r["numerator"], "numerator"
    return None, ""


def comparison_rows(all_rows, policies, rps):
    idx = {}
    for r in all_rows:
        idx.setdefault((r["variant"], r["policy"], r["reward_policy"]), []).append(r)
    out = []
    for p in policies:
        for rp in rps:
            a = idx.get(("A", p, rp), [])
            d = idx.get(("D_rewards", p, rp), [])
            ak = {(r["metric"], r["key"], r["kind"]): r for r in a}
            dk = {(r["metric"], r["key"], r["kind"]): r for r in d}
            # 지표 블록 순서는 A 의 순서, 같은 지표 안에서는 A 의 키 뒤에 D_rewards 에만 있는 키
            metrics = []
            for r in a + d:
                if r["metric"] not in metrics:
                    metrics.append(r["metric"])
            for metric in metrics:
                keys = [k for k in ak if k[0] == metric] + [k for k in dk if k[0] == metric and k not in ak]
                if metric == "same_seed_vs_A":
                    continue   # D_rewards 에만 있는 값 (A 자신과의 비교는 없다) → metrics 표에만 둔다
                for k in keys:
                    ra, rd = ak.get(k), dk.get(k)
                    va, ba = row_value(ra)
                    vd, bd = row_value(rd)
                    diff = round(vd - va, P2.RATE_DIGITS) if (va is not None and vd is not None and ba == bd) else None
                    out.append({"policy": p, "reward_policy": rp, "metric": k[0], "key": k[1], "kind": k[2],
                                "a_numerator": ra["numerator"] if ra else None, "a_denominator": ra["denominator"] if ra else None,
                                "a_rate": ra["rate"] if ra else None, "a_mean": ra["mean"] if ra else None,
                                "d_numerator": rd["numerator"] if rd else None, "d_denominator": rd["denominator"] if rd else None,
                                "d_rate": rd["rate"] if rd else None, "d_mean": rd["mean"] if rd else None,
                                "diff": diff, "diff_basis": (ba if diff is not None else "")})
    return out


# ---------------------------------------------------------------- 표 (markdown)

def fmt_side(num, den, rate, mean):
    if num is None and rate is None and mean is None:
        return "null"
    if rate is not None:
        return "%.1f%% (%d/%d)" % (rate * 100.0, num, den)
    if mean is not None:
        return "%.2f (%d/%d)" % (mean, num, den)
    if den is None:
        return str(num)
    return "null (%d/%d)" % (num, den)


def fmt_diff(r):
    if r["diff"] is None:
        return "null"
    if r["diff_basis"] == "rate":
        return "%+.1f%%p" % (r["diff"] * 100.0)
    if r["diff_basis"] == "numerator":
        return "%+d" % r["diff"]
    return "%+.2f" % r["diff"]


def tables_markdown(cmp_rows, policies, rps):
    idx = {}
    for r in cmp_rows:
        idx[(r["policy"], r["reward_policy"], r["metric"], r["key"], r["kind"])] = r

    def cell3(p, rp, metric, key, kind):
        r = idx.get((p, rp, metric, key, kind))
        if r is None:
            return ["-", "-", "-"]
        return [fmt_side(r["a_numerator"], r["a_denominator"], r["a_rate"], r["a_mean"]),
                fmt_side(r["d_numerator"], r["d_denominator"], r["d_rate"], r["d_mean"]), fmt_diff(r)]

    def find_kind(p, rp, metric, key):
        for (p2, rp2, m, k, kd) in idx:
            if (p2, rp2, m, k) == (p, rp, metric, key):
                return kd
        return ""

    L = []
    L.append("자동 정책의 선택을 센 값이다. 사람의 선택이나 재미의 근거가 아니다. 차이 = D_rewards - A. `null` = 분모 0 또는 해당 없음.")
    L.append("")

    def simple_table(title, specs):
        L.append("### " + title)
        L.append("")
        L.append("| 전투 정책 | 보상 정책 | " + " | ".join("%s A | %s D_rewards | 차이" % (s[0], s[0]) for s in specs) + " |")
        L.append("|---|---|" + "---|---|---|" * len(specs))
        for p in policies:
            for rp in rps:
                cells = []
                for (_label, metric, key, kind) in specs:
                    cells += cell3(p, rp, metric, key, kind if kind is not None else find_kind(p, rp, metric, key))
                L.append("| %s | %s | %s |" % (p, rp, " | ".join(cells)))
        L.append("")

    simple_table("표 1. 7층 전체 회차 결과 (분모: 회차 60, 전투당 턴은 치른 전투 수)", [
        ("승률", "win_rate", "wins", ""),
        ("전투당 턴", "turns_per_battle", "turns_per_battle", "mean_not_rate"),
        ("회차당 턴", "battle_turns", "turns_per_run", "mean_not_rate"),
        ("타임아웃", "timeouts", "timeout", "")])
    simple_table("표 2. 전투 보상 화면의 칸별 선택률 (그 칸을 고른 화면 / 그 칸이 존재한 화면)", [
        ("화면 수(회차당)", "reward_screen_count", "screens_per_run", "battle_reward_mean_not_rate"),
        ("0번 칸", "reward_slot_pick", "slot_0", "battle_reward"),
        ("1번 칸", "reward_slot_pick", "slot_1", "battle_reward"),
        ("2번 칸", "reward_slot_pick", "slot_2", "battle_reward")])
    simple_table("표 3. 최종 빌드 다양성 (고유 빌드 서명 수 / 승패 종료 회차 수. 타임아웃 제외)", [
        ("고유 서명", "relic_diversity", "distinct_combos", "")])
    simple_table("표 4. 턴 단위 계측 (분모: 제출 턴 수 / 전략 유효 비교 수)", [
        ("융합 턴 비중", "fusion_turn_share", "turns_with_fusion", ""),
        ("전략 변화율", "strategy_change", "changed", None)])

    L.append("### 표 5. 상위 빌드 서명 (서명별 회차 수 / 승패 종료 회차 수, 조합마다 상위 %d개)" % TOP_SIGNATURES)
    L.append("")
    L.append("| 전투 정책 | 보상 정책 | 변형 | 순위 | 빌드 서명 | 빈도 |")
    L.append("|---|---|---|---|---|---|")
    for p in policies:
        for rp in rps:
            for side, label in (("a", "A"), ("d", "D_rewards")):
                rows = [r for r in cmp_rows if r["policy"] == p and r["reward_policy"] == rp and r["metric"] == "relic_combo"
                        and r[side + "_numerator"] is not None]
                rows.sort(key=lambda r: (-r[side + "_numerator"], r["key"]))
                for i, r in enumerate(rows[:TOP_SIGNATURES]):
                    L.append("| %s | %s | %s | %d | %s | %s |" % (p, rp, label, i + 1, r["key"],
                             fmt_side(r[side + "_numerator"], r[side + "_denominator"], r[side + "_rate"], None)))
    L.append("")

    def wide_table(title, metric, kind):
        keys = []
        for r in cmp_rows:
            if r["metric"] == metric and (kind is None or r["kind"] == kind) and r["key"] not in keys:
                keys.append(r["key"])
        for p in policies:
            L.append("### %s — 전투 정책 %s" % (title, p))
            L.append("")
            L.append("| 항목 | " + " | ".join("%s A | %s D_rewards | 차이" % (rp, rp) for rp in rps) + " |")
            L.append("|---|" + "---|---|---|" * len(rps))
            for k in keys:
                cells = []
                for rp in rps:
                    kd = kind
                    if kd is None:
                        kd = next((r["kind"] for r in cmp_rows if r["policy"] == p and r["reward_policy"] == rp
                                   and r["metric"] == metric and r["key"] == k), "")
                    cells += cell3(p, rp, metric, k, kd)
                L.append("| %s | %s |" % (k, " | ".join(cells)))
            L.append("")

    wide_table("표 6. 유물별 선택률, 전투 보상 화면 (획득 화면 수 / 제시된 화면 수)", "reward_relic_pick", "battle_reward")
    wide_table("표 7. 카드별 선택률 (제출 계획에 들어간 장수 / 손패에 나온 장수)", "card_usage", None)
    wide_table("표 8. 융합 사용률 (레시피 제출 횟수 / 전체 제출 융합)", "fusion_share", None)
    return "\n".join(L).rstrip("\n") + "\n"


# ---------------------------------------------------------------- 전체 조립

def build(groups, issues, regression_rows, regression_missing, baseline, exp_json, seeds, policies, rps, paths):
    """출력 파일 내용 {파일명: 문자열} 과 전체 판정."""
    expected = [(v, p, rp) for p in policies for rp in rps for v in VARIANTS]
    failures = []
    seed_set = set(seeds)
    completeness = []
    for key in expected:
        g = groups.get(key)
        item = {"variant": key[0], "policy": key[1], "reward_policy": key[2]}
        if g is None:
            item.update({"runs": 0, "ok": False, "reason": "조합 누락"})
        else:
            have = [int(r["seed"]) for r in g["rows"]]
            missing = sorted(seed_set - set(have))
            extra = sorted(set(have) - seed_set)
            item.update({"runs": len(have), "unique_seeds": len(set(have)), "missing_seeds": missing, "unexpected_seeds": extra,
                         "duplicate_seeds": sorted(g["dups"]), "files": g["files"]})
            item["ok"] = not missing and not extra and not g["dups"] and len(have) == len(seeds) and len(g["files"]) == 1
            if not item["ok"]:
                item["reason"] = "누락 %d, 범위 밖 %d, 중복 %d, 파일 %d개" % (len(missing), len(extra), len(g["dups"]), len(g["files"]))
        if not item["ok"]:
            failures.append("완주 검산 실패 %s/%s/%s: %s" % (key + (item["reason"],)))
        completeness.append(item)
    unexpected = sorted(k for k in groups if k not in expected)
    if unexpected:
        failures.append("예상 밖 조합: %s" % unexpected)
    for msg in issues:
        failures.append("입력 문제: " + msg)

    max_slots = 3
    for g in groups.values():
        for r in g["rows"]:
            for s in (r.get("p0_06") or {}).get("screens", []):
                if isinstance(s.get("offered"), list):
                    max_slots = max(max_slots, len(s["offered"]))
    all_rows, group_info = [], []
    for key in sorted((k for k in groups if k in expected), key=combo_order):
        g = groups[key]
        a_key = ("A", key[1], key[2])
        a_rows = groups[a_key]["rows"] if (key[0] != "A" and a_key in groups) else None
        rows, info = aggregate_combo(key, g, a_rows, max_slots)
        all_rows.extend(rows)
        group_info.append(info)
        bad = sorted(k for k, v in info["checks"].items() if not v)
        if bad:
            failures.append("집계 검산 실패 %s/%s/%s: %s" % (key + (",".join(bad),)))
    total_runs = sum(i["runs"] for i in group_info)
    want_total = len(expected) * len(seeds)
    if total_runs != want_total:
        failures.append("총 회차 %d ≠ 기대 %d" % (total_runs, want_total))

    cmp_rows = comparison_rows(all_rows, policies, rps)
    csv_metrics = to_csv(all_rows, CSV_COLUMNS)
    csv_cmp = to_csv(cmp_rows, CMP_COLUMNS)
    roundtrip = from_csv(csv_metrics, CSV_COLUMNS) == all_rows and from_csv(csv_cmp, CMP_COLUMNS) == cmp_rows
    if not roundtrip:
        failures.append("CSV 와 JSON 행 불일치")

    # 기준 로그 대조
    ignore = set(P2.NON_RESULT_FIELDS) | EXTRA_FIELDS
    reg = {}
    base_a, base_a_missing = baseline.get("A", ([], "원기록 없음"))
    reg["plain_A_vs_baseline"] = exact_compare("옵션 생략 A (regression 폴더) 대 captures/sim_v13 A", regression_rows, base_a,
                                               policies, seeds, ignore, regression_missing or base_a_missing)
    first_a = [r for p in policies for r in groups.get(("A", p, "first"), {}).get("rows", [])]
    reg["explicit_first_A_vs_baseline"] = exact_compare("--reward-policy=first A 대 captures/sim_v13 A", first_a, base_a,
                                                        policies, seeds, ignore, base_a_missing)
    reg["explicit_first_A_vs_plain_A"] = exact_compare("--reward-policy=first A 대 옵션 생략 A (계측 카운터 포함, ms 제외)", first_a,
                                                       regression_rows, policies, seeds, {"ms"}, regression_missing)
    base_d, base_d_missing = baseline.get("D_rewards", ([], "원기록 없음"))
    first_d = [r for p in policies for r in groups.get(("D_rewards", p, "first"), {}).get("rows", [])]
    reg["explicit_first_D_rewards_vs_baseline"] = exact_compare("--reward-policy=first D_rewards 대 captures/sim_v13 D_rewards", first_d,
                                                                base_d, policies, seeds, ignore, base_d_missing)
    for name, r in reg.items():
        if r["ok"] is False:
            failures.append("기준 대조 불일치 %s: %s" % (name, r["reason"]))
    exp_res = experiments_check(groups, exp_json, policies, rps)
    if exp_res["ok"] is False:
        failures.append("실험 설정 검산 실패")

    # A 와 D_rewards 는 같은 보상 정책·같은 시드 범위를 쓴다 → first 에서 A 의 화면이 전부 0번 칸인지 등은 record 검산에 포함
    ok = not failures
    checks_doc = {
        "task": "P0-06", "ok": ok, "failures": failures,
        "expected": {"variants": VARIANTS, "policies": policies, "reward_policies": rps,
                     "seed_from": min(seeds), "seed_to_inclusive": max(seeds), "seeds_per_combo": len(seeds),
                     "combos": len(expected), "total_runs": want_total},
        "found": {"combos": len(group_info), "total_runs": total_runs},
        "completeness": completeness,
        "csv_matches_json": roundtrip,
        "regression": reg,
        "experiments": exp_res,
        "paths": paths,
    }
    metrics_doc = {
        "task": "P0-06",
        "note": "자동 정책(전투 simple/greedy/survival × 보상 first/random/build_fit)의 선택을 센 값이다. 사람의 선택·재미의 근거가 아니다.",
        "scope": {"policy_applied_phases": list(APPLIED_PHASES), "first_candidate_phases": ["start_relic", "treasure"],
                  "note": "보상 정책은 전투 보상 화면에만 적용한다. 시작 유물·보물은 기존대로 첫 칸. 상점 구매는 이 기록에 없다(종료 시 보유 목록에는 들어간다)."},
        "definitions": {
            "reward_relic_pick": "numerator = 그 유물을 획득한 화면 수, denominator = 그 유물이 후보로 제시된 화면 수. kind=battle_reward 는 전투 보상 화면만, all_screens 는 시작 유물·보물 포함.",
            "reward_slot_pick": "numerator = 그 칸(slot_0 = 첫 칸)을 고른 화면 수, denominator = 그 칸이 존재한 화면 수(후보 수 > 칸 번호).",
            "reward_screen_count": "numerator = 유물을 획득한 화면 수 합, denominator = 회차 수, mean = 평균. 비율 아님.",
            "reward_errors": "numerator = take_reward_relic() 실패 또는 잘못된 칸 번호로 성공 집계에서 제외된 건수, denominator = 회차 수.",
            "relic_diversity": "빌드 서명 = 회차 종료 시 relic_ids 를 id 순으로 정렬해 '+' 로 이은 것(빈 목록은 '(none)'). numerator = 고유 서명 수, denominator = 승패로 끝난 회차 수(타임아웃 제외).",
            "relic_combo": "서명별 회차 수 / 승패로 끝난 회차 수. 빈도 내림차순, 같으면 서명 문자열 순.",
            "timeouts": "outcome == timeout 인 회차 수 / 전체 회차 수 (별도 집계).",
            "win_rate": "승리 회차 수 / 전체 회차 수 (7층 전체 회차 결과).",
            "battle_turns": "회차 행 turns(전투에서 실행한 턴 수) 합 / 회차 수.",
            "turns_per_battle": "회차 행 turns 합 / 치른 전투 수(이긴 전투 수 + 패배·타임아웃으로 끝난 전투 1).",
            "card_usage / fusion_share / fusion_turn_share / strategy_change / strategy_skipped": "P0-02 정의 그대로 (턴 단위 계측. 분모는 손패 장수 / 제출 융합 수 / 제출 턴 수 / 유효 비교 수).",
            "same_seed_vs_A": "같은 전투 정책·같은 보상 정책·같은 시드에서 A 는 승리가 아닌데 D_rewards 는 승리(loss_to_win), 그 반대(win_to_loss).",
            "sample_size": "분모로 쓰인 표본 수. numerator 에 값을 적고 denominator 는 비운다.",
        },
        "zero_denominator": "분모가 0 이면 rate 는 JSON null, CSV 빈칸",
        "columns": CSV_COLUMNS,
        "groups": group_info,
        "rows": all_rows,
    }
    cmp_doc = {"task": "P0-06", "note": "조합(전투 정책 × 보상 정책)마다 A 값, D_rewards 값, 차이(D_rewards - A). diff_basis = 차이를 낸 값(rate / mean / numerator). 한쪽이 null 이면 diff 는 null.",
               "columns": CMP_COLUMNS, "rows": cmp_rows}
    files = {
        "p0_06_metrics.csv": csv_metrics,
        "p0_06_metrics.json": dump_json(metrics_doc),
        "p0_06_comparison.csv": csv_cmp,
        "p0_06_comparison.json": dump_json(cmp_doc),
        "p0_06_checks.json": dump_json(checks_doc),
        "p0_06_tables.md": tables_markdown(cmp_rows, policies, rps),
    }
    return files, ok, checks_doc


def parse_seeds(text):
    a, b = text.split("-")
    return list(range(int(a), int(b) + 1))


def main(argv=None):
    ap = argparse.ArgumentParser(description="P0-06 보상 선택 정책 비교 집계")
    ap.add_argument("--input")
    ap.add_argument("--regression")
    ap.add_argument("--baseline")
    ap.add_argument("--experiments", default="data/experiments.json")
    ap.add_argument("--out")
    ap.add_argument("--seeds", default="0-59", help="조합마다 있어야 하는 시드 범위 (양끝 포함)")
    ap.add_argument("--policies", default=",".join(POLICY_ORDER))
    ap.add_argument("--reward-policies", default=",".join(REWARD_ORDER))
    ap.add_argument("--verify", action="store_true", help="파일을 쓰지 않고 --out 의 기존 파일과 재생성 결과를 대조")
    ap.add_argument("--self-test", action="store_true")
    a = ap.parse_args(argv)
    if a.self_test:
        return self_test()
    if not (a.input and a.regression and a.baseline and a.out):
        ap.error("--input, --regression, --baseline, --out 이 필요합니다")
    groups, issues = load_raw(a.input)
    if not groups:
        print("입력 없음: " + a.input)
        return 2
    policies = [p for p in a.policies.split(",") if p]
    rps = [p for p in a.reward_policies.split(",") if p]
    seeds = parse_seeds(a.seeds)
    regression_rows, regression_missing = load_plain(a.regression, "A")
    baseline = {v: load_plain(a.baseline, v) for v in VARIANTS}
    exp_json = None
    if os.path.exists(a.experiments):
        with open(a.experiments, encoding="utf-8-sig") as f:
            exp_json = json.load(f)
    paths = {k: v.replace("\\", "/") for k, v in (("input", a.input), ("regression", a.regression), ("baseline", a.baseline),
                                                  ("experiments", a.experiments))}
    files, ok, checks = build(groups, issues, regression_rows, regression_missing, baseline, exp_json, seeds, policies, rps, paths)
    verify_bad = []
    if a.verify:
        for name in OUT_FILES:
            path = os.path.join(a.out, name)
            if not os.path.exists(path):
                verify_bad.append(name + " (없음)")
                continue
            with open(path, encoding="utf-8", newline="") as f:
                if f.read() != files[name]:
                    verify_bad.append(name)
    else:
        os.makedirs(a.out, exist_ok=True)
        for name in OUT_FILES:
            with open(os.path.join(a.out, name), "w", encoding="utf-8", newline="") as f:
                f.write(files[name])
    print("task=P0-06 combos=%d/%d runs=%d/%d ok=%s csv_matches_json=%s" % (
        checks["found"]["combos"], checks["expected"]["combos"], checks["found"]["total_runs"], checks["expected"]["total_runs"],
        ok, checks["csv_matches_json"]))
    for name, r in checks["regression"].items():
        print("regression[%s] ok=%s matched=%s/%s (%s)" % (name, r["ok"], r.get("matched"), r["expected_keys"], r.get("reason")))
    print("experiments ok=%s default.growth_rewards=%s" % (checks["experiments"]["ok"], checks["experiments"]["default_growth_rewards"]))
    for msg in checks["failures"]:
        print("실패: " + msg)
    if a.verify:
        print("verify: %s" % ("재생성 결과가 기존 파일 %d개와 같음" % len(OUT_FILES) if not verify_bad else "불일치 " + ", ".join(verify_bad)))
    return 1 if (not ok or verify_bad) else 0


# ---------------------------------------------------------------- 자체 검사 (파일을 만들지 않는다)

def _synthetic(seeds=(0, 1), policies=("greedy",), rps=("first", "random", "build_fit")):
    relics = ["r1", "r2", "r3", "r4"]
    exp_default = {"growth_rewards": False, "growth_relics": False}
    exp_json = {"default": dict(exp_default), "growth_rewards": {"groups": {"g": ["r1"]}, "survival": ["r2"], "low_hp_ratio": 0.45}}
    cfg = {"groups": {"g": ["r1"]}, "survival": ["r2"], "low_hp_ratio": 0.45}
    groups = {}
    for p in policies:
        for rp in rps:
            for v in VARIANTS:
                rows = []
                for s in seeds:
                    slot = 0 if rp == "first" else (s % 3 if rp == "random" else 0)
                    offered = ["r1", "r2", "r3"]
                    screens = [{"phase": "reward", "layer": 0, "offered": offered, "taken": offered[slot], "slot": slot, "applied": True},
                               {"phase": "treasure", "layer": 2, "offered": ["r4"], "taken": "r4", "slot": 0, "applied": False}]
                    taken = [offered[slot], "r4"]
                    rows.append({"variant": v, "policy": p, "reward_policy": rp, "seed": s, "outcome": "victory" if s % 2 == 0 else "defeat",
                                 "turns": 10, "battles": 2, "healed": 0, "relic_ids": list(taken), "relics": 2, "ms": 1,
                                 "p0_02": {"hand_seen": {}, "plan_cards": {}, "fusion_recipes": {}, "fusion_total": 0, "turns_submitted": 10,
                                           "turns_with_fusion": 0, "guard_slots": 0, "empty_slots": 0, "state_mutations": 0,
                                           "strategy_reason": "synthetic"},
                                 "p0_04": {"reward_screens": 2, "reward_offered": {"r1": 1, "r2": 1, "r3": 1, "r4": 1},
                                           "reward_taken": {t: 1 for t in taken}, "max_turn_heal": 0, "relic_triggers": {}, "aux_triggers": {}},
                                 "p0_06": {"screens": screens, "errors": []}})
                exp = dict(exp_default)
                exp["growth_rewards"] = v == "D_rewards"
                meta = {"variant": v, "policy": p, "reward_policy": rp, "card_ids": [], "base_fusion_ids": [], "relic_ids": relics,
                        "growth_relic_ids": [], "experiments": exp, "build_fit_config": cfg,
                        "reward_policy_scope": {"applied_phases": ["reward"]}}
                groups[(v, p, rp)] = {"rows": rows, "meta": meta, "turns": None, "files": ["f"], "dups": []}
    return groups, exp_json


def _run_build(groups, exp_json, seeds=(0, 1), policies=("greedy",), rps=("first", "random", "build_fit"), issues=()):
    strip = lambda r: {k: v for k, v in r.items() if k not in ("p0_06", "reward_policy")}
    reg_rows = [strip(r) for p in policies for r in groups.get(("A", p, "first"), {"rows": []})["rows"]]
    base = {"A": ([{k: v for k, v in r.items() if not k.startswith("p0_")} for r in reg_rows], None),
            "D_rewards": ([], "원기록 없음")}
    return build(groups, list(issues), reg_rows, None, base, exp_json, list(seeds), list(policies), list(rps), {})


def self_test():
    import copy
    passed, failed = [0], [0]

    def check(ok, msg):
        if ok:
            passed[0] += 1
        else:
            failed[0] += 1
            print("FAIL: " + msg)

    groups, exp_json = _synthetic()
    # turns 로그가 없는 합성 입력이므로 turn_log_present 만 실패해야 한다 → 그 검사를 뺀 판정용 도우미
    def verdict(g, e=exp_json, **kw):
        files, ok, checks = _run_build(g, e, **kw)
        fails = [f for f in checks["failures"] if "turn_log_present" not in f or f.split(": ")[-1] != "turn_log_present"]
        return files, checks, fails

    files, checks, fails = verdict(groups)
    check(fails == [], "정상 합성 입력: turn_log_present 외 실패 없음 (%s)" % fails)
    check(checks["found"]["combos"] == 6 and checks["found"]["total_runs"] == 12, "조합 6, 회차 12")
    check(checks["regression"]["plain_A_vs_baseline"]["ok"] is True and checks["regression"]["explicit_first_A_vs_baseline"]["ok"] is True
          and checks["regression"]["explicit_first_A_vs_plain_A"]["ok"] is True, "기준 대조 3종 일치")
    check(checks["regression"]["explicit_first_D_rewards_vs_baseline"]["ok"] is None, "원기록이 없으면 ok = null")
    check(checks["experiments"]["ok"] is True and checks["experiments"]["pairs"][0]["diff_keys"] == ["growth_rewards"], "실험 설정 차이 = growth_rewards 하나")
    rows = json.loads(files["p0_06_metrics.json"])["rows"]

    def get(v, rp, metric, key, kind):
        return next(r for r in rows if (r["variant"], r["reward_policy"], r["metric"], r["key"], r["kind"]) == (v, rp, metric, key, kind))

    r = get("A", "first", "reward_slot_pick", "slot_0", "battle_reward")
    check((r["numerator"], r["denominator"], r["rate"]) == (2, 2, 1.0), "first: 0번 칸 2/2")
    r = get("A", "random", "reward_slot_pick", "slot_1", "battle_reward")
    check((r["numerator"], r["denominator"], r["rate"]) == (1, 2, 0.5), "random: 1번 칸 1/2 (분모 = 그 칸이 존재한 화면)")
    r = get("A", "random", "reward_slot_pick", "slot_1", "all_screens")
    check((r["numerator"], r["denominator"]) == (1, 2), "all_screens: 후보 1개 화면은 1번 칸 분모에 들어가지 않는다")
    r = get("A", "random", "reward_slot_pick", "slot_0", "all_screens")
    check((r["numerator"], r["denominator"]) == (3, 4), "all_screens: 0번 칸 3/4")
    r = get("A", "first", "reward_relic_pick", "r1", "battle_reward")
    check((r["numerator"], r["denominator"], r["rate"]) == (2, 2, 1.0), "유물 선택률: 획득 2 / 제시 2")
    r = get("A", "first", "reward_relic_pick", "r4", "battle_reward")
    check((r["numerator"], r["denominator"], r["rate"]) == (0, 0, None), "분모 0 → rate null")
    check(",reward_relic_pick,r4,battle_reward,0,0,," in files["p0_06_metrics.csv"], "분모 0 → CSV 빈칸")
    r = get("A", "first", "relic_diversity", "distinct_combos", "")
    check((r["numerator"], r["denominator"]) == (1, 2), "빌드 서명: 고유 1 / 종료 회차 2")
    r = get("A", "random", "relic_diversity", "distinct_combos", "")
    check((r["numerator"], r["denominator"]) == (2, 2), "random: 고유 서명 2")
    check(get("A", "first", "relic_combo", "r1+r4", "")["numerator"] == 2, "서명은 id 순 정렬 (r1+r4)")
    r = get("A", "first", "turns_per_battle", "turns_per_battle", "mean_not_rate")
    check((r["numerator"], r["denominator"]) == (20, 5), "전투당 턴: 턴 20 / 치른 전투 5 (승리 2 + 패배 회차 2+1)")
    cmp_rows = json.loads(files["p0_06_comparison.json"])["rows"]
    c = next(x for x in cmp_rows if (x["reward_policy"], x["metric"], x["key"], x["kind"]) == ("random", "reward_slot_pick", "slot_1", "battle_reward"))
    check(c["a_rate"] == 0.5 and c["d_rate"] == 0.5 and c["diff"] == 0.0 and c["diff_basis"] == "rate", "비교표: A, D_rewards, 차이")
    c = next(x for x in cmp_rows if (x["reward_policy"], x["metric"], x["key"], x["kind"]) == ("first", "reward_relic_pick", "r4", "battle_reward"))
    check(c["diff"] is None and c["diff_basis"] == "", "비교표: 한쪽이 null 이면 차이 null")
    check(from_csv(files["p0_06_comparison.csv"], CMP_COLUMNS) == cmp_rows, "비교 CSV 왕복 = JSON 행")
    files2, _c2, _f2 = verdict(copy.deepcopy(groups))
    check(files2 == files, "같은 입력 → 같은 출력 (행 순서·값)")
    order = [(r["policy"], r["reward_policy"], r["variant"]) for r in rows]
    seen = []
    for o in order:
        if o not in seen:
            seen.append(o)
    check(seen == [("greedy", rp, v) for rp in REWARD_ORDER for v in VARIANTS], "행 순서: 전투 정책 → 보상 정책 → 변형")

    # 실패 사례: 누락 / 중복 / 조합 누락
    g = copy.deepcopy(groups)
    g[("A", "greedy", "random")]["rows"].pop()
    _f, _c, fails = verdict(g)
    check(any("완주 검산 실패 A/greedy/random" in f for f in fails) and any("총 회차" in f for f in fails), "시드 누락 검출")
    g = copy.deepcopy(groups)
    g[("D_rewards", "greedy", "first")]["dups"].append(1)
    _f, _c, fails = verdict(g)
    check(any("완주 검산 실패 D_rewards/greedy/first" in f for f in fails), "중복 시드 검출")
    g = copy.deepcopy(groups)
    del g[("D_rewards", "greedy", "build_fit")]
    _f, _c, fails = verdict(g)
    check(any("조합 누락" in f for f in fails), "조합 누락 검출")
    # 실패 사례: 획득 id 가 제시 후보에 없음 / 칸 불일치 / first 인데 다른 칸 / 정책 미적용 화면에서 다른 칸
    g = copy.deepcopy(groups)
    g[("A", "greedy", "random")]["rows"][0]["p0_06"]["screens"][0]["taken"] = "r4"
    _f, c, fails = verdict(g)
    check(any("p0_06_records_valid" in f for f in fails), "제시 후보에 없는 획득 id 검출")
    g = copy.deepcopy(groups)
    g[("A", "greedy", "random")]["rows"][0]["p0_06"]["screens"][0]["slot"] = 2
    _f, c, fails = verdict(g)
    check(any("p0_06_records_valid" in f for f in fails), "칸 번호와 획득 id 불일치 검출")
    g = copy.deepcopy(groups)
    s0 = g[("A", "greedy", "first")]["rows"][0]
    s0["p0_06"]["screens"][0].update({"slot": 1, "taken": "r2"})
    s0["relic_ids"] = ["r2", "r4"]
    s0["p0_04"]["reward_taken"] = {"r2": 1, "r4": 1}
    _f, c, fails = verdict(g)
    check(any("p0_06_records_valid" in f for f in fails), "first 인데 0번 칸이 아닌 선택 검출")
    g = copy.deepcopy(groups)
    g[("A", "greedy", "random")]["rows"][0]["p0_04"]["reward_screens"] = 3
    _f, c, fails = verdict(g)
    check(any("p0_06_records_valid" in f for f in fails), "p0_04 카운터와 화면 기록 불일치 검출")
    g = copy.deepcopy(groups)
    g[("A", "greedy", "random")]["rows"][0]["relic_ids"] = ["r4"]
    _f, c, fails = verdict(g)
    check(any("p0_06_records_valid" in f for f in fails), "획득 id 가 종료 시 보유 목록에 없음 검출")
    # 실패 사례: 실험 설정 / 기준 대조
    g = copy.deepcopy(groups)
    g[("D_rewards", "greedy", "first")]["meta"]["experiments"]["growth_relics"] = True
    _f, c, fails = verdict(g)
    check(c["experiments"]["ok"] is False and "실험 설정 검산 실패" in fails, "다른 실험이 함께 켜지면 검출")
    e2 = copy.deepcopy(exp_json)
    e2["default"]["growth_rewards"] = True
    _f, c, fails = verdict(groups, e2)
    check(c["experiments"]["ok"] is False, "default.growth_rewards 가 true 면 검출")
    g = copy.deepcopy(groups)
    files_b, ok_b, checks_b = build(g, [], [dict(r, turns=11) for r in g[("A", "greedy", "first")]["rows"]], None,
                                    {"A": ([{"policy": "greedy", "seed": s, "turns": 10, "outcome": "victory" if s % 2 == 0 else "defeat"} for s in (0, 1)], None),
                                     "D_rewards": ([], "원기록 없음")}, exp_json, [0, 1], ["greedy"], list(REWARD_ORDER), {})
    check(checks_b["regression"]["plain_A_vs_baseline"]["ok"] is False and checks_b["regression"]["explicit_first_A_vs_baseline"]["ok"] is True
          and not ok_b, "옵션 생략 A 가 기준과 다르면 불일치")
    # 오류 기록은 성공 집계에서 제외
    g = copy.deepcopy(groups)
    row = g[("A", "greedy", "random")]["rows"][1]
    row["p0_06"]["errors"].append({"reason": "take_failed"})
    row["p0_06"]["screens"].pop(0)
    row["relic_ids"] = ["r4"]
    files_e, _c, _fe = verdict(g)
    rows_e = json.loads(files_e["p0_06_metrics.json"])["rows"]
    re_ = next(r for r in rows_e if (r["variant"], r["reward_policy"], r["metric"]) == ("A", "random", "reward_errors"))
    rs_ = next(r for r in rows_e if (r["variant"], r["reward_policy"], r["metric"], r["kind"]) == ("A", "random", "reward_screen_count", "battle_reward_mean_not_rate"))
    check(re_["numerator"] == 1 and rs_["numerator"] == 1, "선택 실패는 오류로 세고 성공 화면 집계에서 제외")

    print("SELF-TEST: %d passed, %d failed" % (passed[0], failed[0]))
    return 0 if failed[0] == 0 else 1


if __name__ == "__main__":
    for _stream in (sys.stdout, sys.stderr):
        try:
            _stream.reconfigure(errors="replace")
        except Exception:
            pass
    sys.exit(main())
