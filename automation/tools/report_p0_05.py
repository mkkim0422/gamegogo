#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""P0-05 화염 폭풍 공격 감소 비교 (A / F_roles 8·6 / F_roles_6_4 6·4) 검증 + 보고서 표 생성. 표준 라이브러리만 쓴다.

입력 (전부 읽기만 한다)
  --raw      tests/sim_exp.gd --metrics=1 원자료 폴더 (<변형>__<정책>__<from>_<to>.jsonl / .meta.json)
  --opp      tests/sim_opp_p0_05.gd 가 만든 동시 기회 집계 json (단일 턴 집계)
  --metrics  automation/tools/aggregate_sim_p0_02.py 가 만든 metrics.json (대조용. 이 스크립트는 원자료에서 따로 다시 센다)
  --baseline-check  같은 집계기가 만든 baseline_check.json
  --experiments     data/experiments.json
출력
  --out 폴더에 p0_05_summary.json (모든 수치 + 검사 결과), p0_05_tables.md (보고서에 넣는 표)
  --check-report <md> 를 주면 그 파일에 p0_05_tables.md 의 표 줄이 전부 그대로 들어 있는지도 검사한다.

정의 (분모 0 이면 비율은 null)
  완주        outcome 이 victory 또는 defeat 인 회차 수 / 기대 회차 수(시드 수)
  승률        outcome == victory 인 회차 수 / 전체 회차 수
  융합 비중   그 레시피가 제출 계획에 들어간 횟수 / 그 변형×정책의 전체 제출 융합 횟수 (p0_02.fusion_recipes / p0_02.fusion_total)
  같은 시드   같은 정책·같은 시드의 두 변형 회차를 짝지어 비교 (패→승, 승→패, 전투 턴 수 차이)
  전투 턴     회차 행 turns (그 회차의 모든 전투에서 실행한 턴 수 합)
자동 정책의 선택을 센 값이다. 사람의 선택·재미의 근거가 아니다.

종료 코드: 0 = 검사 전부 통과, 1 = 검사 실패, 2 = 입력 없음/인자 오류.
"""
import argparse
import glob
import json
import os
import sys

VARIANTS = ["A", "F_roles", "F_roles_6_4"]
POLICIES = ["simple", "greedy", "survival"]
LABEL = {"A": "A 현행 (피해 46, 감소 없음)", "F_roles": "F_roles (피해 44, 감소 8/6)", "F_roles_6_4": "F_roles_6_4 (피해 44, 감소 6/4)"}
PAIRS = [("A", "F_roles"), ("A", "F_roles_6_4"), ("F_roles", "F_roles_6_4")]
EXPECT_FW = {"A": (46, None, None), "F_roles": (44, 8, 6), "F_roles_6_4": (44, 6, 4)}
OPP_PARTS = [("non_boss", "보스 아님"), ("boss", "보스"), ("all", "합계")]


def rate(num, den):
    return round(num / den, 6) if den else None


def pct(num, den):
    """'12.3% (n/d)'. 분모 0 이면 'null (n/0)'."""
    if not den:
        return "null (%d/%d)" % (num, den)
    return "%.1f%% (%d/%d)" % (100.0 * num / den, num, den)


def read_jsonl(path):
    out = []
    with open(path, encoding="utf-8-sig") as f:
        for line in f:
            line = line.strip()
            if line:
                out.append(json.loads(line))
    return out


def load_raw(raw_dir):
    """(변형, 정책) → {"rows": 전체 행(중복 포함), "meta": meta, "files": [...]}"""
    groups = {}
    for path in sorted(glob.glob(os.path.join(raw_dir, "*.jsonl"))):
        if path.endswith(".turns.jsonl"):
            continue
        meta_path = path[:-len(".jsonl")] + ".meta.json"
        meta = {}
        if os.path.exists(meta_path):
            with open(meta_path, encoding="utf-8-sig") as f:
                meta = json.load(f)
        for r in read_jsonl(path):
            g = groups.setdefault((str(r.get("variant")), str(r.get("policy"))), {"rows": [], "meta": meta, "files": []})
            g["rows"].append(r)
            if os.path.basename(path) not in g["files"]:
                g["files"].append(os.path.basename(path))
    return groups


def group_stats(rows, seeds, storm, focus):
    by_seed = {}
    dups = []
    for r in rows:
        s = int(r["seed"])
        if s in by_seed:
            dups.append(s)
        else:
            by_seed[s] = r
    missing = [s for s in seeds if s not in by_seed]
    extra = sorted(s for s in by_seed if s not in set(seeds))
    uniq = [by_seed[s] for s in sorted(by_seed)]
    outcomes = {}
    for r in uniq:
        outcomes[str(r.get("outcome"))] = outcomes.get(str(r.get("outcome")), 0) + 1
    wins = outcomes.get("victory", 0)
    complete = wins + outcomes.get("defeat", 0)
    timeouts = [int(r["seed"]) for r in uniq if r.get("outcome") == "timeout"]
    unfinished = [int(r["seed"]) for r in uniq if r.get("outcome") not in ("victory", "defeat")]
    recipes, total = {}, 0
    for r in uniq:
        m = r.get("p0_02") or {}
        total += int(m.get("fusion_total", 0))
        for k, v in (m.get("fusion_recipes") or {}).items():
            recipes[k] = recipes.get(k, 0) + int(v)
    turns = sum(int(r.get("turns", 0)) for r in uniq)
    n = len(uniq)
    return {
        "rows_in_files": len(rows), "runs": n, "expected_runs": len(seeds),
        "duplicate_seeds": sorted(dups), "missing_seeds": missing, "unexpected_seeds": extra,
        "outcomes": outcomes, "complete": complete, "timeouts": len(timeouts), "timeout_seeds": timeouts,
        "unfinished_seeds": unfinished,
        "wins": wins, "win_rate": rate(wins, n),
        "fusion_total": total, "fusion_recipes": dict(sorted(recipes.items())),
        "storm_count": recipes.get(storm, 0), "storm_share": rate(recipes.get(storm, 0), total),
        "focus_count": recipes.get(focus, 0), "focus_share": rate(recipes.get(focus, 0), total),
        "turns_sum": turns, "turns_mean": (round(turns / n, 6) if n else None),
        "_by_seed": by_seed,
    }


def pair_stats(a, b, seeds):
    """같은 정책의 두 변형을 시드로 짝지어 비교 (a → b)."""
    common = [s for s in seeds if s in a["_by_seed"] and s in b["_by_seed"]]
    l2w, w2l, turn_changed, any_changed = [], [], 0, 0
    d_sum = 0
    both_win, bw_a, bw_b = 0, 0, 0
    for s in common:
        ra, rb = a["_by_seed"][s], b["_by_seed"][s]
        wa, wb = ra.get("outcome") == "victory", rb.get("outcome") == "victory"
        if not wa and wb:
            l2w.append(s)
        if wa and not wb:
            w2l.append(s)
        ta, tb = int(ra.get("turns", 0)), int(rb.get("turns", 0))
        d_sum += tb - ta
        if ta != tb:
            turn_changed += 1
        if ta != tb or ra.get("outcome") != rb.get("outcome") or ra.get("hp_end") != rb.get("hp_end"):
            any_changed += 1
        if wa and wb:
            both_win += 1
            bw_a += ta
            bw_b += tb
    n = len(common)
    return {"pairs": n, "loss_to_win": len(l2w), "loss_to_win_seeds": l2w, "win_to_loss": len(w2l), "win_to_loss_seeds": w2l,
            "net": len(l2w) - len(w2l), "turns_changed": turn_changed, "result_changed": any_changed,
            "turns_diff_sum": d_sum, "turns_diff_mean": (round(d_sum / n, 6) if n else None),
            "both_win": both_win,
            "both_win_turns_mean_from": (round(bw_a / both_win, 6) if both_win else None),
            "both_win_turns_mean_to": (round(bw_b / both_win, 6) if both_win else None)}


def f2(x):
    return "null" if x is None else "%.2f" % x


def build_tables(S):
    L = []
    storm, focus = S["storm"], S["focus"]
    L.append("#### 표 1. 변형×정책 9행 — 전체 회차 결과 (7층 1지역, 시드 0~199, 조합당 200판)")
    L.append("")
    L.append("| 변형 | 정책 | 완주 (승+패 / 200) | 타임아웃 | 승리 수 / 200 · 승률 | 화염 폭풍 선택 수 · 전체 융합 중 비중 | 집중 화염 선택 수 · 전체 융합 중 비중 | 평균 전투 턴 |")
    L.append("|---|---|---|---|---|---|---|---|")
    for v in VARIANTS:
        for p in POLICIES:
            g = S["groups"]["%s|%s" % (v, p)]
            L.append("| %s | %s | %d/%d | %d | %s | %s | %s | %s |" % (
                v, p, g["complete"], g["expected_runs"], g["timeouts"], pct(g["wins"], g["runs"]),
                pct(g["storm_count"], g["fusion_total"]), pct(g["focus_count"], g["fusion_total"]), f2(g["turns_mean"])))
    L.append("")
    L.append("#### 표 2. 같은 시드 비교 — 전체 회차 결과 (같은 정책·같은 시드 200쌍)")
    L.append("")
    L.append("| 정책 | 비교 (앞 → 뒤) | 패→승 | 승→패 | 순변화 | 전투 턴 수가 달라진 시드 | 평균 전투 턴 차이 (뒤 − 앞) | 양쪽 다 이긴 시드 수 | 그 시드들의 평균 전투 턴 (앞 → 뒤) |")
    L.append("|---|---|---|---|---|---|---|---|---|")
    for p in POLICIES:
        for (a, b) in PAIRS:
            x = S["pairs"]["%s|%s|%s" % (p, a, b)]
            L.append("| %s | %s → %s | %d | %d | %+d | %d/%d | %s | %d | %s → %s |" % (
                p, a, b, x["loss_to_win"], x["win_to_loss"], x["net"], x["turns_changed"], x["pairs"],
                "null" if x["turns_diff_mean"] is None else "%+.2f" % x["turns_diff_mean"], x["both_win"],
                f2(x["both_win_turns_mean_from"]), f2(x["both_win_turns_mean_to"])))
    L.append("")
    L.append("#### 표 3. 동시 기회 턴의 선택 — 단일 턴 집계 (전체 회차 결과가 아니다)")
    L.append("")
    L.append("분모 = 손패에서 화염 폭풍(`%s`)과 집중 화염(`%s`)이 둘 다 합법 융합 기회인 제출 턴 수. 분모 = 둘 다 + 화염 폭풍만 + 집중 화염만 + 둘 다 미선택." % (storm, focus))
    L.append("")
    L.append("| 변형 | 정책 | 구분 | 전체 제출 턴 | 동시 기회 턴 (분모) | 둘 다 선택 | 화염 폭풍만 | 집중 화염만 | 둘 다 미선택 | 화염 폭풍을 넣은 턴 | 집중 화염을 넣은 턴 | 둘 중 하나라도 넣은 턴 중 화염 폭풍 쪽 | 화2+풍2 손패 턴 |")
    L.append("|---|---|---|---|---|---|---|---|---|---|---|---|---|")
    for v in VARIANTS:
        for p in POLICIES:
            o = S["opportunity"]["%s|%s" % (v, p)]
            for part, ko in OPP_PARTS:
                b = o[part]
                picked = b["both"] + b["storm_only"] + b["focus_only"]
                L.append("| %s | %s | %s | %d | %d | %d | %d | %d | %d | %s | %s | %s | %d |" % (
                    v, p, ko, b["turns"], b["opp"], b["both"], b["storm_only"], b["focus_only"], b["neither"],
                    pct(b["storm_planned"], b["opp"]), pct(b["focus_planned"], b["opp"]),
                    pct(b["storm_planned"], picked), b["opp_two_pairs"]))
    L.append("")
    return "\n".join(L) + "\n"


def main(argv=None):
    ap = argparse.ArgumentParser(description="P0-05 검증 + 표 생성")
    ap.add_argument("--raw", required=True)
    ap.add_argument("--opp", required=True)
    ap.add_argument("--metrics", required=True)
    ap.add_argument("--baseline-check", required=True)
    ap.add_argument("--experiments", default="data/experiments.json")
    ap.add_argument("--experiments-before", default="", help="작업 시작본 사본. 주면 바이트 단위로 같은지 검사한다")
    ap.add_argument("--seeds", default="0-199")
    ap.add_argument("--out", required=True)
    ap.add_argument("--check-report", default="")
    a = ap.parse_args(argv)
    lo, hi = a.seeds.split("-")
    seeds = list(range(int(lo), int(hi) + 1))
    groups = load_raw(a.raw)
    if not groups:
        print("입력 없음: " + a.raw)
        return 2
    checks = {}
    S = {"task": "P0-05", "note": "자동 정책(simple/greedy/survival)의 선택을 센 값이다. 사람의 선택·재미의 근거가 아니다.",
         "raw_dir": a.raw.replace("\\", "/"), "seeds": [seeds[0], seeds[-1]], "variants": VARIANTS, "policies": POLICIES,
         "groups": {}, "pairs": {}, "opportunity": {}, "effective_fusions": {}}

    # 집중 화염 id 는 로드된 레시피(meta.effective_fusions 의 ko)에서 확인한다
    meta_a = groups.get(("A", "greedy"), {}).get("meta", {})
    eff_a = meta_a.get("effective_fusions", {})
    storm = next((k for k, v in eff_a.items() if v.get("ko") == "화염 폭풍"), None)
    focus = next((k for k, v in eff_a.items() if v.get("ko") == "집중 화염"), None)
    S["storm"], S["focus"] = storm, focus
    checks["recipe_ids_found_in_loaded_recipes"] = storm == "fire_wind" and focus == "wind_fire"

    # 1) 완주: 변형×정책별 시드가 정확히 한 번씩, 타임아웃 0, 총 행 수
    stats = {}
    for v in VARIANTS:
        for p in POLICIES:
            g = groups.get((v, p))
            st = group_stats(g["rows"] if g else [], seeds, storm, focus)
            st["files"] = g["files"] if g else []
            stats[(v, p)] = st
            S["groups"]["%s|%s" % (v, p)] = {k: val for k, val in st.items() if not k.startswith("_")}
    total_rows = sum(st["rows_in_files"] for st in stats.values())
    S["total_rows"] = total_rows
    S["unexpected_groups"] = sorted("%s|%s" % k for k in groups if k not in stats)
    checks["nine_groups_only"] = not S["unexpected_groups"] and all(st["runs"] > 0 for st in stats.values())
    checks["total_rows_eq_expected"] = total_rows == len(VARIANTS) * len(POLICIES) * len(seeds)
    checks["each_seed_exactly_once"] = all(not st["duplicate_seeds"] and not st["missing_seeds"] and not st["unexpected_seeds"] for st in stats.values())
    checks["no_timeouts_all_complete"] = all(st["timeouts"] == 0 and st["complete"] == len(seeds) for st in stats.values())
    S["failed_or_unfinished"] = [{"variant": v, "policy": p, "missing": st["missing_seeds"], "duplicate": st["duplicate_seeds"], "unfinished": st["unfinished_seeds"]}
                                 for (v, p), st in stats.items() if st["missing_seeds"] or st["duplicate_seeds"] or st["unfinished_seeds"]]

    # 2) 같은 시드 비교
    for p in POLICIES:
        for (x, y) in PAIRS:
            S["pairs"]["%s|%s|%s" % (p, x, y)] = pair_stats(stats[(x, p)], stats[(y, p)], seeds)

    # 3) 집계기(metrics.json) 와 대조: 승리 수, 융합 선택 수·분모, 턴 합, A 대비 전환
    with open(a.metrics, encoding="utf-8-sig") as f:
        mdoc = json.load(f)
    mrow = {(r["variant"], r["policy"], r["metric"], r["key"]): r for r in mdoc["rows"]}
    diffs = []
    for (v, p), st in stats.items():
        def want(metric, key, num, den):
            r = mrow.get((v, p, metric, key))
            if r is None or r["numerator"] != num or r["denominator"] != den:
                diffs.append({"variant": v, "policy": p, "metric": metric, "key": key, "raw": [num, den],
                              "metrics_json": None if r is None else [r["numerator"], r["denominator"]]})
        want("win_rate", "wins", st["wins"], st["runs"])
        want("fusion_share", storm, st["storm_count"], st["fusion_total"])
        want("fusion_share", focus, st["focus_count"], st["fusion_total"])
        want("battle_turns", "turns_per_run", st["turns_sum"], st["runs"])
        want("timeouts", "timeout", st["timeouts"], st["runs"])
        if v != "A":
            x = S["pairs"]["%s|A|%s" % (p, v)]
            want("same_seed_vs_A", "loss_to_win", x["loss_to_win"], x["pairs"])
            want("same_seed_vs_A", "win_to_loss", x["win_to_loss"], x["pairs"])
    S["metrics_json_diffs"] = diffs
    checks["raw_recount_matches_metrics_json"] = not diffs
    checks["aggregator_checks_ok"] = bool(mdoc.get("checks_ok")) and bool(mdoc.get("csv_matches_json"))

    # 4) 동시 기회 (단일 턴 집계): 분모 = 네 칸의 합, 보스 + 보스 아님 = 합계, 전체 제출 턴 = 회차 turns 합, 융합 선택과 모순 없음
    with open(a.opp, encoding="utf-8-sig") as f:
        odoc = json.load(f)
    opp_ok = bool(odoc.get("checks_ok")) and odoc.get("storm") == storm and odoc.get("focus") == focus
    seen = set()
    for g in odoc["groups"]:
        key = (g["variant"], g["policy"])
        seen.add(key)
        if key not in stats:
            opp_ok = False
            continue
        S["opportunity"]["%s|%s" % key] = {part: g[part] for part, _ko in OPP_PARTS}
        for part, _ko in OPP_PARTS:
            b = g[part]
            if b["opp"] != b["both"] + b["storm_only"] + b["focus_only"] + b["neither"]:
                opp_ok = False
            if b["storm_planned"] != b["both"] + b["storm_only"] or b["focus_planned"] != b["both"] + b["focus_only"]:
                opp_ok = False
            if b["both"] > b["opp_two_pairs"] or b["one_sided"] != 0:
                opp_ok = False
        for k in g["all"]:
            if g["all"][k] != g["boss"][k] + g["non_boss"][k]:
                opp_ok = False
        st = stats[key]
        if g["all"]["turns"] != st["turns_sum"]:
            opp_ok = False
        # 융합을 넣은 턴 수 <= 융합 제출 횟수 (한 턴에 같은 융합 두 번 가능) 이고, 기회 밖에서는 제출될 수 없다
        if g["all"]["storm_planned"] > st["storm_count"] or g["all"]["focus_planned"] > st["focus_count"]:
            opp_ok = False
        if (st["storm_count"] > 0) != (g["all"]["storm_planned"] > 0) or (st["focus_count"] > 0) != (g["all"]["focus_planned"] > 0):
            opp_ok = False
    checks["opportunity_denominator_eq_sum_of_four"] = opp_ok and seen == set(stats)

    # 5) 기본값·실효 레시피
    with open(a.experiments, encoding="utf-8-sig") as f:
        exp_text = f.read()
    exp_doc = json.loads(exp_text)
    fr = exp_doc.get("fusion_roles", {}).get("fire_wind", {})
    checks["experiments_default_fusion_roles_false"] = exp_doc.get("default", {}).get("fusion_roles") is False
    checks["experiments_all_defaults_off"] = all(v in (False, "") for v in exp_doc.get("default", {}).values())
    checks["experiments_8_6_definition_kept"] = (fr.get("value"), fr.get("attack_reduce"), fr.get("attack_reduce_boss")) == (44, 8, 6)
    if a.experiments_before:
        with open(a.experiments_before, "rb") as f1, open(a.experiments, "rb") as f2:
            checks["experiments_json_identical_to_start"] = f1.read() == f2.read()
    eff_ok = True
    for v in VARIANTS:
        per_policy = []
        for p in POLICIES:
            m = (groups.get((v, p)) or {}).get("meta", {})
            e = m.get("effective_fusions", {})
            fw = e.get(storm, {})
            got = (fw.get("value"), fw.get("attack_reduce"), fw.get("attack_reduce_boss"))
            if got != EXPECT_FW[v]:
                eff_ok = False
            others = {k: val for k, val in e.items() if k != storm}
            if others != {k: val for k, val in eff_a.items() if k != storm}:
                eff_ok = False
            if bool(m.get("experiments", {}).get("fusion_roles")) != (v != "A"):
                eff_ok = False
            if any(val not in (False, "") for k, val in m.get("experiments", {}).items() if k != "fusion_roles"):
                eff_ok = False
            per_policy.append(got)
        S["effective_fusions"][v] = {"fire_wind": {"value": EXPECT_FW[v][0], "attack_reduce": EXPECT_FW[v][1], "attack_reduce_boss": EXPECT_FW[v][2]},
                                     "same_in_all_policies": len(set(per_policy)) == 1, "from_meta": [list(x) for x in per_policy]}
    checks["effective_recipes_44_with_8_6_and_6_4"] = eff_ok

    # 6) A 회귀 (집계기의 baseline_check.json)
    with open(a.baseline_check, encoding="utf-8-sig") as f:
        bc = json.load(f)
    va = bc.get("variants", {}).get("A", {})
    S["baseline"] = {"A_outcome_turns": {"ok": bc.get("ok"), "matched": bc.get("matched"), "expected_keys": bc.get("expected_keys"), "reason": bc.get("reason")},
                     "A_all_common_fields": {"ok": va.get("ok"), "matched": va.get("matched"), "expected_keys": va.get("expected_keys"),
                                             "compared_fields": len(va.get("compared_fields", [])), "reason": va.get("reason")},
                     "other_variants": {v: {"ok": r.get("ok"), "matched": r.get("matched"), "expected_keys": r.get("expected_keys"), "reason": r.get("reason")}
                                        for v, r in bc.get("variants", {}).items() if v != "A"}}
    checks["baseline_A_seeds_0_59_match"] = bc.get("ok") is True and va.get("ok") is True and va.get("matched") == 180
    checks["baseline_no_variant_failed"] = not bc.get("variants_failed")

    tables = build_tables(S)
    if a.check_report:
        with open(a.check_report, encoding="utf-8-sig") as f:
            rep = f.read().replace("\r\n", "\n")
        missing = [ln for ln in tables.split("\n") if ln.startswith("|") and ln not in rep]
        S["report_missing_table_lines"] = missing
        checks["report_tables_match_raw_recount"] = not missing
    S["checks"] = checks
    S["checks_ok"] = all(checks.values())
    os.makedirs(a.out, exist_ok=True)
    with open(os.path.join(a.out, "p0_05_summary.json"), "w", encoding="utf-8", newline="\n") as f:
        json.dump(S, f, ensure_ascii=False, indent=1)
        f.write("\n")
    with open(os.path.join(a.out, "p0_05_tables.md"), "w", encoding="utf-8", newline="\n") as f:
        f.write(tables)
    print("total_rows=%d checks_ok=%s" % (total_rows, S["checks_ok"]))
    for k, v in checks.items():
        print("  %s: %s" % (k, v))
    for x in S["failed_or_unfinished"]:
        print("  미완료 %s/%s: 누락 %s 중복 %s 미종료 %s" % (x["variant"], x["policy"], x["missing"], x["duplicate"], x["unfinished"]))
    return 0 if S["checks_ok"] else 1


if __name__ == "__main__":
    for _stream in (sys.stdout, sys.stderr):
        try:
            _stream.reconfigure(errors="replace")
        except Exception:
            pass
    sys.exit(main())
