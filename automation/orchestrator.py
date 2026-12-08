# -*- coding: utf-8 -*-
"""ELEMENTAL 무인 개발 관리자.

작업 하나의 흐름:  지시 생성(검수자) -> 구현(Claude) -> 객관 게이트(Godot 테스트) -> 검수(검수자) -> 합격 시 커밋 / 불합격 시 수정 반복(최대 3회) / 그래도 안 되면 롤백 후 보류.

- 개발은 별도 worktree(브랜치 night/auto)에서만 한다. main / v13 에 병합하지 않는다.
- 공식 CLI 만 쓴다: claude -p (개발), codex exec (검수, 로그인돼 있을 때), agy -p (검수, 대체).
- API 키 환경변수는 자식 프로세스에서 지운다 (구독 로그인만 사용, 추가 과금 방지).
사용:  python orchestrator.py run [--hours 6] [--only TASK_ID] [--max-tasks N]
       python orchestrator.py status | report | doctor
"""
import argparse, datetime, json, os, re, shutil, subprocess, sys, time
from pathlib import Path

for _s in (sys.stdout, sys.stderr):
    try:
        _s.reconfigure(encoding="utf-8", errors="replace")
    except Exception:
        pass

AUTO = Path(__file__).resolve().parent
PROJECT = AUTO.parent
CFG = json.loads((AUTO / "config.json").read_text(encoding="utf-8"))
WORKTREE = (PROJECT.parent / CFG["worktree_dir"]).resolve()
BRANCH = CFG["branch"]
GODOT = CFG["godot"]
STATE_F, QUEUE_F = AUTO / "STATE.json", AUTO / "TASK_QUEUE.json"
LOCK_F, STOP_F = AUTO / "night.lock", AUTO / "STOP"
RUNS, LOGS, BUILDS = AUTO / "runs", AUTO / "logs", AUTO / "builds"
S_NEW, S_SENT, S_DEV, S_REVIEW, S_FIX, S_PASS, S_HOLD = "미전달", "전달 완료", "개발 중", "검수 중", "수정 필요", "검수 통과", "보류"
LIMIT_PAT = re.compile(r"usage limit|rate limit|limit reached|quota|exceeded your|too many requests|resource_exhausted|credit balance", re.I)
TESTS = ["test_runner", "test_v1", "test_exp", "test_v13"]


class StopRun(Exception):
    pass


class LimitHit(Exception):
    pass


EXHAUSTED = set()   # 이번 실행에서 사용량 제한에 걸린 에이전트
USAGE = {}          # 에이전트별 호출 수·소요 시간
CHAINS = {          # 역할별 우선순위 (앞이 막히면 뒤가 대행)
    "director": ["codex", "gemini", "claude"],   # 지시서·중요 판단: GPT/Codex
    "review": ["gemini", "claude", "codex"],      # 반복 검수: Gemini (막히면 파일을 읽을 수 있는 Claude 별도 세션)
    "final": ["codex", "gemini", "claude"],       # 마지막 시도의 최종 판정: GPT/Codex
}


def keep_awake(on):
    """실행 중 PC 자동 절전 방지 (시스템 설정은 바꾸지 않는다. 프로세스가 끝나면 풀린다)."""
    try:
        import ctypes
        ctypes.windll.kernel32.SetThreadExecutionState(0x80000000 | (0x00000001 if on else 0))
    except Exception:
        pass


def used(backend, t0):
    u = USAGE.setdefault(backend, {"calls": 0, "seconds": 0})
    u["calls"] += 1
    u["seconds"] += int(time.time() - t0)


def now():
    return datetime.datetime.now().strftime("%Y-%m-%d %H:%M:%S")


def log(msg):
    LOGS.mkdir(exist_ok=True)
    line = "[%s] %s" % (now(), msg)
    with open(LOGS / ("night_%s.log" % datetime.date.today().isoformat()), "a", encoding="utf-8") as f:
        f.write(line + "\n")
    try:
        print(line, flush=True)
    except Exception:
        pass


def load_json(p, default=None):
    for cand in (p, Path(str(p) + ".bak")):
        try:
            return json.loads(cand.read_text(encoding="utf-8"))
        except Exception:
            continue
    return default


def save_json(p, obj):
    """임시 파일에 쓰고 바꿔치기 + 직전본 .bak (중간에 꺼져도 마지막 정상 상태가 남는다)."""
    tmp = Path(str(p) + ".tmp")
    tmp.write_text(json.dumps(obj, ensure_ascii=False, indent=1), encoding="utf-8")
    if p.exists():
        shutil.copy2(p, str(p) + ".bak")
    os.replace(tmp, p)


def free_gb():
    return shutil.disk_usage(str(PROJECT)).free / 1e9


def child_env():
    env = dict(os.environ)
    for k in ("ANTHROPIC_API_KEY", "ANTHROPIC_AUTH_TOKEN", "OPENAI_API_KEY", "GEMINI_API_KEY", "GOOGLE_API_KEY", "CLAUDECODE", "CLAUDE_CODE_ENTRYPOINT"):
        env.pop(k, None)
    env["PYTHONIOENCODING"] = "utf-8"
    return env


def kill_tree(pid):
    subprocess.run(["taskkill", "/PID", str(pid), "/T", "/F"], capture_output=True)


def run_proc(cmd, cwd, out_path, stdin_text=None, timeout=3600, deadline=None):
    """자식 실행. 5초마다 STOP 파일·시간 한도를 본다. 반환 (exit_code, 출력 텍스트, 사유)."""
    out_path.parent.mkdir(parents=True, exist_ok=True)
    with open(out_path, "wb") as fo:
        p = subprocess.Popen(cmd, cwd=str(cwd), stdin=subprocess.PIPE if stdin_text is not None else subprocess.DEVNULL,
                             stdout=fo, stderr=subprocess.STDOUT, env=child_env())
        if stdin_text is not None:
            try:
                p.stdin.write(stdin_text.encode("utf-8"))
                p.stdin.close()
            except Exception:
                pass
        t0, why = time.time(), ""
        while p.poll() is None:
            time.sleep(5)
            if STOP_F.exists():
                why = "stop"
            elif time.time() - t0 > timeout:
                why = "timeout"
            elif deadline and time.time() > deadline + 600:
                why = "deadline"
            if why:
                kill_tree(p.pid)
                break
        code = p.wait()
    text = out_path.read_bytes().decode("utf-8", "replace")
    if why == "stop":
        raise StopRun("긴급 정지 파일(STOP) 감지")
    return code, text, why


def git(args, cwd=None, check=True):
    r = subprocess.run(["git"] + args, cwd=str(cwd or WORKTREE), capture_output=True)
    out = r.stdout.decode("utf-8", "replace").strip()
    if check and r.returncode != 0:
        raise RuntimeError("git %s 실패: %s" % (" ".join(args), r.stderr.decode("utf-8", "replace")[:400]))
    return out


# ------------------------------------------------------------------ 환경

def which(name):
    for n in (name + ".cmd", name + ".exe", name):
        w = shutil.which(n)
        if w:
            return w
    return None


def codex_ready():
    c = which("codex")
    if not c:
        return False
    r = subprocess.run([c, "login", "status"], capture_output=True, env=child_env())
    t = (r.stdout + r.stderr).decode("utf-8", "replace").lower()
    return r.returncode == 0 and "not logged in" not in t


def agy_path():
    p = Path(os.path.expanduser("~")) / ".gemini" / "bin" / "agy.exe"
    return str(p) if p.exists() else which("agy")


def available(backend):
    if backend in EXHAUSTED or backend in CFG.get("disabled", []):
        return False
    if backend == "codex":
        return codex_ready()
    if backend == "gemini":
        return bool(agy_path())
    return bool(which("claude"))


def chain(role):
    return [b for b in CHAINS[role] if available(b)]


def ensure_worktree(base_ref):
    if not (WORKTREE / ".git").exists():
        branches = git(["branch", "--list", BRANCH], cwd=PROJECT)
        if branches:
            git(["worktree", "add", str(WORKTREE), BRANCH], cwd=PROJECT)
        else:
            git(["worktree", "add", "-b", BRANCH, str(WORKTREE), base_ref], cwd=PROJECT)
        log("worktree 생성: %s (브랜치 %s, 기준 %s)" % (WORKTREE, BRANCH, base_ref))
    if not (WORKTREE / ".godot").exists():
        log("worktree 첫 임포트 (Godot 리소스 캐시 생성)")
        run_proc([GODOT, "--headless", "--path", ".", "--import"], WORKTREE, LOGS / "import.txt", timeout=1800)
    if git(["rev-parse", "--abbrev-ref", "HEAD"]) != BRANCH:
        raise RuntimeError("worktree 가 %s 브랜치가 아님" % BRANCH)


def rollback(ref):
    git(["reset", "--hard", ref])
    git(["clean", "-fd", "-e", ".godot"])


# ------------------------------------------------------------------ 게이트 (객관 검사)

def run_tests(run_dir, deadline=None):
    """Godot 테스트 4종. 통과 수가 기준선보다 줄거나 SCRIPT ERROR 가 있으면 실패."""
    res = {}
    extra = sorted(p.stem for p in (WORKTREE / "tests").glob("test_*.gd") if p.stem not in TESTS)
    for t in TESTS + extra:
        if not (WORKTREE / "tests" / (t + ".gd")).exists():
            res[t] = {"ok": False, "why": "테스트 파일 없음"}
            continue
        code, text, why = run_proc([GODOT, "--headless", "--path", ".", "--script", "res://tests/%s.gd" % t], WORKTREE, run_dir / ("test_%s.txt" % t), timeout=1500, deadline=deadline)
        m = re.findall(r"RESULT:\s*(\d+)\s*(?:checks\s*)?passed,\s*(\d+)\s*failed", text)
        errs = len(re.findall(r"SCRIPT ERROR|Parse Error|^ERROR", text, re.M))
        passed, failed = (int(m[-1][0]), int(m[-1][1])) if m else (-1, -1)
        res[t] = {"ok": bool(m) and failed == 0 and errs == 0 and code == 0 and not why, "passed": passed, "failed": failed, "errors": errs, "exit": code, "why": why}
    return res


def gate_ok(res, baseline):
    probs = []
    for t, r in res.items():
        if not r["ok"]:
            probs.append("%s 실패 (통과 %s, 실패 %s, 오류 %s, %s)" % (t, r.get("passed"), r.get("failed"), r.get("errors"), r.get("why", "")))
        elif baseline.get(t) and r["passed"] < baseline[t]:
            probs.append("%s 통과 수 감소 %d → %d (기존 검사 삭제 의심)" % (t, baseline[t], r["passed"]))
    return probs


# ------------------------------------------------------------------ 에이전트 호출

def _call_one(backend, prompt_file, out_dir, tag, deadline, attach=()):
    short = "파일 %s 을 읽고 그 안의 지시를 그대로 수행하라. 프로젝트 파일은 읽기만 하고 어떤 파일도 수정·삭제·생성하지 마라. 셸 명령(터미널)을 실행하지 마라 — 무인 모드에서는 권한이 없어 응답 전체가 무효가 된다. 파일 읽기·검색 도구만 써라. 테스트는 관리자가 이미 돌려 로그 파일로 남겼다. 답은 그 파일이 요구한 형식으로만 출력하라." % str(prompt_file)
    raw = out_dir / ("%s_%s_raw.txt" % (tag, backend))
    t0 = time.time()
    if backend == "codex":
        last = out_dir / (tag + "_codex_last.txt")
        last.unlink(missing_ok=True)
        # 이 PC 의 읽기 전용 샌드박스에서는 Codex 가 파일을 읽지 못한다(명령 승인 거부, 2026-12-09 확인).
        # 승인 우회 옵션은 쓰지 않고 필요한 자료를 요청문에 붙여 보낸다.
        body = prompt_file.read_text(encoding="utf-8") + "\n\n너는 파일을 읽을 수 없다. 아래 첨부 자료만 근거로 삼고, 첨부에 없어 확인하지 못한 항목(이미지 등)은 criteria 에서 ok 를 null 로 두고 needs_human 에 적어라. 확인 불가만을 이유로 fail 하지 마라. 첨부에서 실제 문제를 찾았을 때만 fail 이다.\n"
        for ap in attach:
            ap = Path(ap)
            if ap.exists():
                body += "\n===== 첨부: %s =====\n%s\n" % (ap.name, ap.read_text(encoding="utf-8", errors="replace")[:150000])
        code, text, why = run_proc([which("codex"), "exec", "-s", "read-only", "-C", str(WORKTREE), "--skip-git-repo-check", "-o", str(last), "-"], WORKTREE, raw, stdin_text=body, timeout=1500, deadline=deadline)
        resp = last.read_text(encoding="utf-8", errors="replace") if last.exists() else ""
        if not resp.strip():
            code = code or 1
    elif backend == "gemini":
        code, text, why = run_proc([agy_path(), "--print-timeout", "1200s", "--output-format", "json", "--add-dir", str(AUTO), "-p=" + short], WORKTREE, raw, timeout=1500, deadline=deadline)
        resp = ""
        try:
            j = json.loads(text[text.index("{"):text.rindex("}") + 1])
            resp = j.get("response", "")
            if j.get("status") not in (None, "SUCCESS"):
                code = code or 1
        except Exception:
            code = code or 1
    else:  # claude 자체 검수 (다른 세션, 읽기 도구만) — 독립성은 가장 약하다
        code, text, why = run_proc([which("claude"), "-p", "--output-format", "json", "--add-dir", str(AUTO), "--allowedTools", "Read", "Glob", "Grep", "--max-turns", "60"],
                                   WORKTREE, raw, stdin_text=prompt_file.read_text(encoding="utf-8"), timeout=1500, deadline=deadline)
        resp = ""
        try:
            j = json.loads(text[text.index("{"):text.rindex("}") + 1])
            resp = str(j.get("result", ""))
            if j.get("is_error"):
                code = code or 1
        except Exception:
            code = code or 1
    used(backend, t0)
    if code != 0 and LIMIT_PAT.search(text):
        raise LimitHit(backend)
    return code, resp, why


def call_reviewer(role, prompt_file, out_dir, tag, deadline, attach=()):
    """역할에 맞는 에이전트에게 묻는다. 사용량 제한·실패 시 다음 순위가 대행한다. 반환 (code, 응답, 사유, 실제 에이전트)."""
    last = (1, "", "에이전트 없음", "")
    for backend in chain(role):
        try:
            code, resp, why = _call_one(backend, prompt_file, out_dir, tag, deadline, attach)
        except LimitHit:
            EXHAUSTED.add(backend)
            log("%s 사용량 제한 → 이번 실행에서 제외, 다음 순위가 대행" % backend)
            if backend == "claude":
                raise StopRun("Claude 사용량 제한 도달")
            continue
        if git(["diff", "--stat"]) or git(["ls-files", "--others", "--exclude-standard"]):
            log("경고: %s 단계 뒤 스테이징되지 않은 변경 감지 → 되돌림 (검수자는 읽기 전용)" % backend)
            git(["checkout", "--", "."], check=False)
            git(["clean", "-fd", "-e", ".godot"], check=False)
        last = (code, resp, why, backend)
        if code == 0 and resp.strip():
            (out_dir / (tag + ".md")).write_text(resp, encoding="utf-8")
            return last
        log("%s 응답 실패(code %s %s) → 다음 순위 시도" % (backend, code, why))
    return last


def call_dev(prompt, out_dir, deadline):
    cmd = [which("claude"), "-p", "--output-format", "json", "--permission-mode", "acceptEdits",
           "--add-dir", str(out_dir), "--allowedTools", "Bash", "Read", "Edit", "Write", "Glob", "Grep", "WebSearch", "WebFetch", "--max-turns", str(CFG.get("dev_max_turns", 200))]
    t0 = time.time()
    code, text, why = run_proc(cmd, WORKTREE, out_dir / "dev_raw.json", stdin_text=prompt, timeout=CFG.get("dev_timeout_min", 75) * 60, deadline=deadline)
    used("claude(개발)", t0)
    resp = text
    try:
        j = json.loads(text[text.index("{"):text.rindex("}") + 1])
        resp = str(j.get("result", ""))
        if j.get("is_error"):
            code = code or 1
    except Exception:
        pass
    if code != 0 and LIMIT_PAT.search(text):
        raise StopRun("Claude 사용량 제한 도달")
    (out_dir / "dev_summary.md").write_text(resp, encoding="utf-8")
    return code, resp, why


def parse_verdict(resp):
    """응답에서 마지막 JSON 객체를 찾는다. 근거 없는 합격은 불합격으로 바꾼다."""
    best = None
    for m in re.finditer(r"\{", resp):
        depth, i = 0, m.start()
        for j in range(i, len(resp)):
            depth += resp[j] == "{"
            depth -= resp[j] == "}"
            if depth == 0:
                try:
                    o = json.loads(resp[i:j + 1])
                    if isinstance(o, dict) and "verdict" in o:
                        best = o
                except Exception:
                    pass
                break
    if not best:
        return {"verdict": "invalid", "evidence": [], "fixes": ["검수 응답에서 판정 JSON을 찾지 못함"]}
    best["verdict"] = str(best.get("verdict", "")).lower()
    ev = [e for e in best.get("evidence", []) if isinstance(e, str) and len(e.strip()) >= 15]
    if best["verdict"] == "pass" and len(ev) < 2:
        best["verdict"] = "fail"
        best.setdefault("fixes", []).append("관리자: 근거(확인한 파일·수치) 2개 미만인 합격 판정은 인정하지 않음")
    return best


def test_digest(rdir):
    out = rdir / "test_digest.txt"
    L = []
    for p in sorted(rdir.glob("test_*.txt")):
        if p.name == "test_digest.txt":
            continue
        lines = p.read_text(encoding="utf-8", errors="replace").splitlines()
        L += ["## " + p.name + " (관리자가 직접 실행한 원문의 끝 25줄)"] + lines[-25:]
    out.write_text(chr(10).join(L), encoding="utf-8")
    return out


LESSONS_F = AUTO / "LESSONS.md"


def harvest_lessons(state):
    """끝난 시도의 불합격 사유·게이트 실패를 LESSONS.md 에 쌓는다 (AI 추가 호출 없음, 중복 제외).
    다음 지시서·구현·검수 요청문에 최근 것이 들어가 같은 실수를 반복하지 않게 한다."""
    seen = set(state.setdefault("lessons_seen", []))
    new = []
    for tid, ts in state.get("tasks", {}).items():
        for h in ts.get("history", []):
            v = h.get("verdict", "")
            if v not in ("fail", "hold", "invalid"):
                continue
            src = "게이트" if h.get("gate_problems") else "검수(%s)" % h.get("reviewer", "-")
            for f in (h.get("gate_problems") or h.get("fixes") or [])[:5]:
                f = " ".join(str(f).split())[:300]
                key = "%s|%s" % (tid, f[:80])
                if f and key not in seen:
                    seen.add(key)
                    new.append("- [%s %d회차 %s] %s" % (tid, h.get("attempt", 0), src, f))
    if new:
        head = "" if LESSONS_F.exists() else "# 누적 교훈 (자동 기록 — 이전 작업에서 불합격·실패한 이유)\n\n"
        with open(LESSONS_F, "a", encoding="utf-8") as fo:
            fo.write(head + "\n".join(new) + "\n")
        state["lessons_seen"] = sorted(seen)
        log("교훈 %d건 기록" % len(new))


def lessons_text(limit=30):
    if not LESSONS_F.exists():
        return "(아직 없음)"
    lines = [l for l in LESSONS_F.read_text(encoding="utf-8", errors="replace").splitlines() if l.startswith("- ")]
    return "\n".join(lines[-limit:]) or "(아직 없음)"


def code_map():
    """파일을 못 읽는 에이전트용 코드 지도: 파일 목록, 함수 서명, 실험 데이터, 최신 보고서 앞부분."""
    out = RUNS / "_codemap.txt"
    L = []
    for sub in ("scripts", "tests"):
        for p in sorted((WORKTREE / sub).rglob("*.gd")):
            txt = p.read_text(encoding="utf-8", errors="replace")
            L.append("## %s (%d줄)" % (p.relative_to(WORKTREE).as_posix(), txt.count("\n")))
            L += ["  " + ln.strip()[:150] for ln in txt.splitlines() if ln.startswith(("func ", "static func ", "const ", "var ", "class "))][:120]
    L.append("## data/experiments.json\n" + (WORKTREE / "data" / "experiments.json").read_text(encoding="utf-8", errors="replace")[:9000])
    rp = WORKTREE / "docs" / "DEV_REPORT.md"
    if rp.exists():
        L.append("## docs/DEV_REPORT.md (앞부분)\n" + rp.read_text(encoding="utf-8", errors="replace")[:9000])
    out.write_text("\n".join(L)[:140000], encoding="utf-8")
    return out


# ------------------------------------------------------------------ 프롬프트

RULES = """공통 규칙 (어기면 불합격):
- 작업 폴더는 현재 폴더(worktree, 브랜치 %s)뿐이다. 이 폴더 밖의 파일을 만들거나 고치거나 지우지 마라. 특히 C:\\game, 다른 프로젝트, 사용자 세이브(%%APPDATA%%\\Godot), 인증 정보 금지.
- git commit / merge / push / branch 변경을 하지 마라 (커밋은 관리자가 한다). 결제·외부 배포·새 도구 설치 금지.
- 기본 규칙 데이터(cards/fusions/enemies/rules/relics/dungeon.json)의 기본값을 바꾸지 마라. 규칙 변경은 data/experiments.json 의 기본 꺼짐 실험으로만 한다.
- 기존 테스트의 검사를 지우거나 약하게 만들지 마라. 새 동작에는 새 검사를 추가하라.
- 영상·대용량 파일(50MB 초과)을 만들지 마라. 캡처는 PNG 몇 장까지.
- 확인하지 못한 수치·결과를 지어내지 마라. 실행해서 본 것만 적어라. 자동 테스트 통과를 "재미있다"의 근거로 쓰지 마라.
- Godot 실행: "%s" --headless --path . --script res://tests/<이름>.gd  (출력에 SCRIPT ERROR / Parse Error / ERROR 가 있으면 실패다)
""" % (BRANCH, GODOT)


def directive_prompt(task, ctx):
    return """너는 ELEMENTAL 프로젝트의 총괄 디렉터다. 아래 작업 하나에 대해 구현 담당(Claude)에게 줄 개발 지시서를 작성하라.
현재 폴더의 소스(scripts/, data/, tests/, docs/DEV_REPORT.md)를 필요한 만큼 읽고 실제 코드 구조에 맞게 써라.

[디렉터 기준]
%s

[작업]
%s

[이전 작업들의 누적 교훈 — 같은 문제가 생기지 않도록 지시서의 범위·합격 기준에 반영하라]
%s

출력 형식 (마크다운, 한국어, 이 형식만):
# 지시서 %s
## 목표 (3줄 이내)
## 구현 범위 (고칠 파일과 해야 할 일, 구체적으로)
## 하지 말 것
## 합격 기준 (각 항목은 실행 명령 또는 파일 내용으로 기계적으로 확인 가능해야 한다. 최소 3개)
## 사람만 확인할 수 있는 것 (재미·몰입·조작감 — 합격 기준에 넣지 말고 따로 적는다)
""" % (ctx, json.dumps(task, ensure_ascii=False, indent=1), lessons_text(), task["id"])


def dev_prompt(task, directive, attempt, fixes, run_dir):
    p = "너는 ELEMENTAL(Godot 4, GDScript) 구현 담당이다. 아래 지시서를 구현하고 직접 테스트하라.\n\n" + RULES
    p += "\n[이전 작업들의 누적 교훈 — 같은 실수를 반복하지 마라]\n" + lessons_text() + "\n"
    p += "\n[지시서]\n" + directive + "\n"
    if fixes:
        p += "\n[이전 시도(%d회차)의 불합격 사유 — 이것부터 고쳐라]\n- " % (attempt - 1) + "\n- ".join(fixes) + "\n"
    p += """
[끝낼 때 반드시]
1) 테스트 4종(test_runner, test_v1, test_exp, test_v13)과 네가 추가한 테스트를 실행해 통과를 확인한다.
2) 파일 %s 에 JSON 을 쓴다 (이 한 파일만 worktree 밖에 써도 된다):
   {"task": "%s", "summary": "한 일 3줄", "files_changed": ["..."], "tests_run": [{"cmd": "...", "result": "..."}], "evidence": ["실행해서 확인한 사실"], "not_verified": ["확인 못 한 것"], "needs_human": ["사람만 확인할 수 있는 것"]}
""" % (str(run_dir / "RESULT.json"), task["id"])
    return p


def review_prompt(task, directive, run_dir, gate, diff_stat):
    return """너는 ELEMENTAL 프로젝트의 독립 검수자다. 구현 담당이 아래 지시서를 수행했다. 결과를 객관적으로 검수하라.
구현 담당의 말을 믿지 말고 현재 폴더의 실제 파일과 로그를 읽어 확인하라. 어떤 파일도 수정하지 마라.

[지시서]
%s

[관리자가 직접 돌린 테스트 결과 (신뢰 가능)]
%s

[변경 요약 (git diff --stat)]
%s

[읽을 자료]
- 전체 변경: %s
- 구현 담당 보고: %s
- 테스트 로그: %s 폴더의 test_*.txt

[이전 작업들의 누적 교훈 — 같은 문제가 다시 나타났는지도 확인하라]
%s

[판정 규칙]
- 지시서의 합격 기준을 항목별로 확인한다. 하나라도 확인되지 않으면 fail.
- 기본 규칙 데이터 기본값 변경, 기존 검사 삭제·약화, worktree 밖 변경 흔적, 지어낸 수치가 있으면 fail.
- 원화 부족 등 코드로 해결할 수 없는 이유로 진행이 불가능하면 hold.
- 재미·몰입·조작감은 판정하지 말고 needs_human 에 적는다. 자동 테스트 통과를 재미의 근거로 쓰지 않는다.
- pass 는 네가 직접 읽어 확인한 근거(파일 경로·줄·수치)를 evidence 에 2개 이상 적을 때만 가능하다.

마지막에 아래 JSON 하나만 출력하라 (다른 JSON 금지):
{"verdict": "pass|fail|hold", "criteria": [{"item": "합격 기준", "ok": true, "evidence": "확인한 파일·수치"}], "evidence": ["..."], "fixes": ["불합격 시 구체적 수정 지시"], "needs_human": ["..."]}
""" % (directive, json.dumps(gate, ensure_ascii=False), diff_stat, str(run_dir / "diff.patch"), str(run_dir / "RESULT.json"), str(run_dir), lessons_text())


# ------------------------------------------------------------------ 보고서

def write_report(state, queue, reason=""):
    L = ["# ELEMENTAL 무인 개발 아침 보고서", "", "작성: %s" % now(), ""]
    r = state.get("last_run", {})
    L += ["## 실행", "- 시작 %s / 종료 %s" % (r.get("started", "-"), r.get("ended", "-")), "- 중단 사유: %s" % (reason or r.get("stop_reason", "-")),
          "- 에이전트 순서: %s / 개발: claude -p" % r.get("reviewer", "-"),
          "- AI 사용: %s" % (", ".join("%s %d회 %d분" % (k, v["calls"], v["seconds"] // 60) for k, v in r.get("usage", {}).items()) or "-"),
          "- 사용량 제한에 걸린 에이전트: %s" % (", ".join(r.get("exhausted", [])) or "없음"), "- 브랜치: %s (worktree %s) — main·v13 에 병합하지 않았다" % (BRANCH, WORKTREE),
          "- 디스크 여유: %.1fGB" % free_gb(), ""]
    L += ["## 빌드", "- 최신 빌드: %s" % state.get("build_latest", "없음 (이번 실행에서 합격한 작업이 없거나 내보내기 실패)"), "- 이전 정상 빌드: %s" % state.get("build_prev", "-"), ""]
    L += ["## 작업 현황", "| ID | 우선 | 제목 | 상태 | 시도 | 커밋 | 비고 |", "|---|---|---|---|---|---|---|"]
    for t in queue["tasks"]:
        s = state["tasks"].get(t["id"], {})
        L.append("| %s | %s | %s | %s | %s | %s | %s |" % (t["id"], t["priority"], t["title"], s.get("status", S_NEW), s.get("attempts", 0), s.get("commit", "")[:8], str(s.get("note", "")).replace("|", "/")[:120]))
    L += ["", "## 작업별 검수 결과"]
    for t in queue["tasks"]:
        s = state["tasks"].get(t["id"], {})
        if not s.get("history"):
            continue
        L += ["", "### %s %s — %s" % (t["id"], t["title"], s.get("status"))]
        for h in s["history"]:
            L.append("- %d회차: 게이트 %s / 검수(%s) %s" % (h["attempt"], "통과" if not h.get("gate_problems") else "실패", h.get("reviewer", "-"), h.get("verdict", "-")))
            for g in h.get("gate_problems", []):
                L.append("  - 게이트: %s" % g)
            for e in h.get("evidence", [])[:6]:
                L.append("  - 근거: %s" % e)
            for f in h.get("fixes", [])[:6]:
                L.append("  - 수정 지시: %s" % f)
            if h.get("rolled_back"):
                L.append("  - 롤백: %s 로 되돌림" % h["rolled_back"][:8])
        for n in s.get("needs_human", [])[:8]:
            L.append("- **사람 확인 필요**: %s" % n)
        L.append("- 자료: `automation/runs/%s/`" % t["id"])
    nxt = [t for t in queue["tasks"] if state["tasks"].get(t["id"], {}).get("status", S_NEW) in (S_NEW, S_FIX, S_SENT)]
    L += ["", "## 다음 작업"] + (["- %s %s (%s)" % (t["id"], t["title"], t["priority"]) for t in nxt[:6]] or ["- 대기 중인 작업 없음"])
    L += ["", "## 누적 교훈 (다음 작업의 지시·구현·검수에 자동 반영)", lessons_text(15)]
    L += ["", "## 이 보고서의 한계", "- 여기의 '검수 통과'는 AI 검수자와 자동 테스트 기준이다. 재미·몰입감·조작감·그래픽 인상은 사람이 플레이해야 확인된다.", "- 실패·롤백 내역은 위 작업별 기록과 `automation/logs/` 에 있다."]
    (AUTO / "MORNING_REPORT.md").write_text("\n".join(L) + "\n", encoding="utf-8")


# ------------------------------------------------------------------ 메인 루프

def pid_alive(pid):
    r = subprocess.run(["tasklist", "/FI", "PID eq %d" % pid, "/NH"], capture_output=True)
    return str(pid).encode() in r.stdout


def export_build(state):
    if free_gb() < CFG["min_free_gb"]:
        log("디스크 여유 부족 → 빌드 내보내기 생략")
        return
    out = BUILDS / "latest"
    tmp = BUILDS / "latest_tmp"
    shutil.rmtree(tmp, ignore_errors=True)
    tmp.mkdir(parents=True)
    code, text, why = run_proc([GODOT, "--headless", "--path", ".", "--export-release", "Windows Desktop", str(tmp / "ELEMENTAL_night.exe")], WORKTREE, LOGS / "export.txt", timeout=1800)
    if (tmp / "ELEMENTAL_night.exe").exists() and (tmp / "ELEMENTAL_night.pck").exists():
        shutil.rmtree(out, ignore_errors=True)
        os.replace(tmp, out)
        state["build_latest"] = "%s (커밋 %s, %s)" % (out / "ELEMENTAL_night.exe", git(["rev-parse", "--short", "HEAD"]), now())
        log("최신 빌드 내보내기 완료")
    else:
        log("빌드 내보내기 실패 — 이전 빌드 유지")


def do_task(task, state, ctx, deadline):
    ts = state["tasks"].setdefault(task["id"], {"status": S_NEW, "attempts": 0, "history": []})
    tdir = RUNS / task["id"]
    tdir.mkdir(parents=True, exist_ok=True)
    if ts.get("status") != S_FIX and git(["status", "--porcelain"]):
        rollback("HEAD")    # 다른 작업의 잔여물 제거 (수정 필요 상태면 이전 시도의 작업물을 이어 쓴다)
    checkpoint = git(["rev-parse", "HEAD"])
    ts["checkpoint"] = checkpoint
    dfile = tdir / "DIRECTIVE.md"
    if not dfile.exists() or len(dfile.read_text(encoding="utf-8", errors="replace")) < 200:
        pf = tdir / "directive_prompt.md"
        pf.write_text(directive_prompt(task, ctx), encoding="utf-8")
        code, resp, why, who = call_reviewer("director", pf, tdir, "directive", deadline, [code_map()])
        ts["director"] = who
        if code != 0 or "합격 기준" not in resp:
            ts["status"], ts["note"] = S_HOLD, "지시서 생성 실패 (%s)" % (why or "응답 형식 불일치")
            save_json(STATE_F, state)
            return
        dfile.write_text(resp[resp.find("#"):] if "#" in resp else resp, encoding="utf-8")
    directive = dfile.read_text(encoding="utf-8", errors="replace")
    ts["status"] = S_SENT
    save_json(STATE_F, state)
    fixes = ts.get("pending_fixes", [])
    while ts["attempts"] < CFG["max_attempts"]:
        if time.time() > deadline - CFG.get("min_attempt_min", 25) * 60:
            raise StopRun("시간 한도 임박 — 새 시도를 시작하지 않음")
        ts["attempts"] += 1
        n = ts["attempts"]
        rdir = tdir / ("attempt_%d" % n)
        rdir.mkdir(exist_ok=True)
        h = {"attempt": n, "started": now()}
        ts["history"].append(h)
        ts["status"] = S_DEV
        save_json(STATE_F, state)
        log("%s %d회차 개발 시작" % (task["id"], n))
        code, resp, why = call_dev(dev_prompt(task, directive, n, fixes, rdir), rdir, deadline)
        h["dev_exit"], h["dev_why"] = code, why
        git(["add", "-A"])
        diff_stat = git(["diff", "--cached", "--stat", checkpoint])[-3000:]
        (rdir / "diff.patch").write_text(git(["diff", "--cached", checkpoint])[:400000], encoding="utf-8")
        ts["status"] = S_REVIEW
        save_json(STATE_F, state)
        gate = run_tests(rdir, deadline)
        h["gate"] = gate
        probs = gate_ok(gate, state.get("baseline", {}))
        if not diff_stat.strip():
            probs.append("변경된 파일이 없음")
        if not (rdir / "RESULT.json").exists():
            probs.append("RESULT.json 미작성 (개발 종료 코드 %s %s)" % (code, why))
        h["gate_problems"] = probs
        if probs:
            verdict = {"verdict": "fail", "evidence": [], "fixes": probs}
            log("%s %d회차 게이트 실패: %s" % (task["id"], n, "; ".join(probs)[:300]))
        else:
            pf = rdir / "review_prompt.md"
            pf.write_text(review_prompt(task, directive, rdir, gate, diff_stat), encoding="utf-8")
            role = "final" if n >= CFG["max_attempts"] else "review"
            code, resp, why, who = call_reviewer(role, pf, rdir, "review", deadline, [rdir / "diff.patch", rdir / "RESULT.json", test_digest(rdir)])
            verdict = parse_verdict(resp)
            h["reviewer"] = who
            log("%s %d회차 검수(%s): %s" % (task["id"], n, who, verdict["verdict"]))
        h["verdict"], h["evidence"], h["fixes"] = verdict["verdict"], verdict.get("evidence", []), verdict.get("fixes", [])
        ts["needs_human"] = verdict.get("needs_human", ts.get("needs_human", []))
        if verdict["verdict"] == "pass":
            git(["commit", "-q", "-m", "[night] %s %s (검수 통과, %d회차)\n\nCo-Authored-By: Claude Fable 5.2 <noreply@anthropic.com>" % (task["id"], task["title"], n)])
            ts["commit"] = git(["rev-parse", "HEAD"])
            git(["tag", "-f", "night-ok-" + task["id"]])
            ts["status"], ts["note"] = S_PASS, "검수자 %s%s" % (h.get("reviewer", "-"), " (Claude 자체 검수 — 독립 검수 아님)" if h.get("reviewer") == "claude" else "")
            for t, r in gate.items():
                state.setdefault("baseline", {})[t] = max(state.get("baseline", {}).get(t, 0), r["passed"])
            state["passed_this_run"] = state.get("passed_this_run", 0) + 1
            save_json(STATE_F, state)
            return
        if verdict["verdict"] == "hold":
            rollback(checkpoint)
            h["rolled_back"] = checkpoint
            ts["status"], ts["note"] = S_HOLD, "검수자 보류: " + "; ".join(verdict.get("fixes", []) or verdict.get("evidence", []))[:200]
            save_json(STATE_F, state)
            return
        fixes = verdict.get("fixes", []) or ["검수 불합격 (사유 미기재)"]
        ts["pending_fixes"] = fixes
        ts["status"] = S_FIX
        save_json(STATE_F, state)
        # 수정은 이전 시도의 작업물 위에서 이어 간다 (staged 상태 유지)
    rollback(checkpoint)
    ts["history"][-1]["rolled_back"] = checkpoint
    ts["status"], ts["note"] = S_HOLD, "%d회 시도 후에도 불합격 → 롤백" % CFG["max_attempts"]
    save_json(STATE_F, state)


def cmd_run(a):
    AUTO.joinpath("runs").mkdir(exist_ok=True)
    if LOCK_F.exists():
        try:
            pid = int(LOCK_F.read_text().strip())
        except Exception:
            pid = 0
        if pid and pid_alive(pid):
            print("이미 실행 중 (PID %d). 중복 실행하지 않음." % pid)
            return 2
    if STOP_F.exists():
        print("STOP 파일이 있어 시작하지 않음. 지우고 다시 실행: %s" % STOP_F)
        return 3
    LOCK_F.write_text(str(os.getpid()))
    queue = load_json(QUEUE_F)
    state = load_json(STATE_F, {"tasks": {}})
    reason = "대기 작업 없음"
    deadline = time.time() + min(a.hours, CFG["max_hours"]) * 3600
    try:
        if git(["status", "--porcelain"], cwd=PROJECT):
            log("주의: 본 프로젝트에 커밋되지 않은 변경이 있음 (건드리지 않고 worktree 에서만 작업)")
        if not which("claude"):
            raise StopRun("claude CLI 없음")
        keep_awake(True)
        backend = "지시 %s / 검수 %s / 최종 %s" % (">".join(chain("director")), ">".join(chain("review")), ">".join(chain("final")))
        log("에이전트: " + backend)
        ensure_worktree(CFG["base_ref"])
        state["last_run"] = {"started": now(), "reviewer": backend, "pid": os.getpid()}
        state["passed_this_run"] = 0
        # 복구: 중간에 꺼진 작업은 마지막 체크포인트로 되돌린다
        for tid, ts in state["tasks"].items():
            if ts.get("status") in (S_DEV, S_REVIEW, S_SENT):
                if ts.get("checkpoint") and ts.get("status") != S_SENT:
                    rollback(ts["checkpoint"])
                    ts["attempts"] = max(0, ts.get("attempts", 1) - 1)
                    if ts.get("history"):
                        ts["history"][-1]["rolled_back"] = ts["checkpoint"]
                        ts["history"][-1]["verdict"] = "중단됨(복구)"
                ts["status"] = S_FIX if ts.get("attempts") else S_NEW
                log("복구: %s 를 마지막 정상 상태로 되돌림" % tid)
        if not state.get("build_prev"):
            src = PROJECT / "build" / "windows"
            dst = BUILDS / "prev_good"
            if (src / "ELEMENTAL_alpha.exe").exists() and not dst.exists():
                dst.mkdir(parents=True)
                for f in src.iterdir():
                    if f.is_file():
                        shutil.copy2(f, dst / f.name)
            state["build_prev"] = "%s (v1.3 커밋 %s)" % (dst / "ELEMENTAL_alpha.exe", git(["rev-parse", "--short", CFG["base_ref"]], cwd=PROJECT))
        if not state.get("baseline"):
            log("기준선 테스트 실행")
            base = run_tests(RUNS / "_baseline", deadline)
            probs = gate_ok(base, {})
            if probs:
                raise StopRun("기준선 테스트 실패 — 무인 개발을 시작하지 않음: " + "; ".join(probs))
            state["baseline"] = {t: r["passed"] for t, r in base.items()}
        save_json(STATE_F, state)
        harvest_lessons(state)
        ctx = (AUTO / "DIRECTOR_CONTEXT.md").read_text(encoding="utf-8")
        done = 0
        order = {"P0": 0, "P1": 1, "P2": 2}
        while True:
            if STOP_F.exists():
                raise StopRun("긴급 정지 파일(STOP) 감지")
            if time.time() > deadline - CFG.get("min_attempt_min", 25) * 60:
                raise StopRun("시간 한도 (%.1f시간)" % min(a.hours, CFG["max_hours"]))
            if free_gb() < CFG["min_free_gb"]:
                raise StopRun("디스크 여유 %.1fGB < %dGB" % (free_gb(), CFG["min_free_gb"]))
            cand = [t for t in queue["tasks"] if state["tasks"].get(t["id"], {}).get("status", S_NEW) in (S_NEW, S_FIX, S_SENT)
                    and not t.get("blocked") and (not a.only or t["id"] == a.only)
                    and all(state["tasks"].get(d, {}).get("status") == S_PASS for d in t.get("depends", []))]
            for t in queue["tasks"]:
                if t.get("blocked") and t["id"] not in state["tasks"]:
                    state["tasks"][t["id"]] = {"status": S_HOLD, "attempts": 0, "history": [], "note": t["blocked"]}
            if not cand or (a.max_tasks and done >= a.max_tasks):
                reason = "대기 작업 없음" if not cand else "요청한 작업 수(%d) 완료" % a.max_tasks
                break
            cand.sort(key=lambda t: (order.get(t["priority"], 9), queue["tasks"].index(t)))
            task = cand[0]
            log("작업 선택: %s %s" % (task["id"], task["title"]))
            try:
                do_task(task, state, ctx, deadline)
            except StopRun:
                raise
            except Exception as e:
                log("작업 오류 %s: %r" % (task["id"], e))
                ts = state["tasks"].setdefault(task["id"], {"status": S_NEW, "attempts": 0, "history": []})
                ts["errors"] = ts.get("errors", 0) + 1
                if ts.get("checkpoint"):
                    rollback(ts["checkpoint"])
                ts["status"] = S_HOLD if ts["errors"] >= 3 else S_FIX
                ts["note"] = "관리자 오류: %r" % (e,)
                save_json(STATE_F, state)
            done += 1
            harvest_lessons(state)
            save_json(STATE_F, state)
            write_report(state, queue, "진행 중")
    except StopRun as e:
        reason = str(e)
        log("정지: " + reason)
        try:
            for tid, ts in state["tasks"].items():
                if ts.get("status") in (S_DEV, S_REVIEW) and ts.get("checkpoint"):
                    rollback(ts["checkpoint"])
                    ts["attempts"] = max(0, ts.get("attempts", 1) - 1)
                    if ts.get("history"):
                        ts["history"][-1]["verdict"] = "중단됨"
                        ts["history"][-1]["rolled_back"] = ts["checkpoint"]
                    ts["status"] = S_FIX if ts.get("attempts") else S_SENT
        except Exception as e2:
            log("정지 중 롤백 오류: %r" % (e2,))
    except Exception as e:
        reason = "관리자 오류: %r" % (e,)
        log(reason)
    finally:
        try:
            if state.get("passed_this_run") and not STOP_F.exists():
                export_build(state)
        except Exception as e:
            log("빌드 단계 오류: %r" % (e,))
        keep_awake(False)
        state.setdefault("last_run", {})["ended"] = now()
        state["last_run"]["usage"] = USAGE
        state["last_run"]["exhausted"] = sorted(EXHAUSTED)
        state["last_run"]["stop_reason"] = reason
        save_json(STATE_F, state)
        write_report(state, queue, reason)
        LOCK_F.unlink(missing_ok=True)
        log("종료: " + reason)
    return 0


def cmd_status(a):
    queue, state = load_json(QUEUE_F), load_json(STATE_F, {"tasks": {}})
    for t in queue["tasks"]:
        s = state["tasks"].get(t["id"], {})
        print("%-8s %-3s %-10s 시도 %s  %s" % (t["id"], t["priority"], s.get("status", S_NEW), s.get("attempts", 0), t["title"]))
    print("실행 중:", LOCK_F.exists() and pid_alive(int(LOCK_F.read_text().strip() or 0)), "| STOP:", STOP_F.exists(), "| 여유 %.1fGB" % free_gb())


def cmd_doctor(a):
    print("claude:", which("claude"))
    print("codex:", which("codex"), "| 로그인:", codex_ready())
    print("agy:", agy_path())
    for role in CHAINS:
        print("역할 %s:" % role, " > ".join(chain(role)) or "없음")
    print("godot:", GODOT, os.path.exists(GODOT))
    print("worktree:", WORKTREE, (WORKTREE / ".git").exists())
    print("여유: %.1fGB (하한 %dGB)" % (free_gb(), CFG["min_free_gb"]))


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("cmd", choices=["run", "status", "report", "doctor"])
    ap.add_argument("--hours", type=float, default=CFG["max_hours"])
    ap.add_argument("--only", default="")
    ap.add_argument("--max-tasks", type=int, default=0)
    a = ap.parse_args()
    if a.cmd == "run":
        sys.exit(cmd_run(a))
    elif a.cmd == "status":
        cmd_status(a)
    elif a.cmd == "doctor":
        cmd_doctor(a)
    else:
        write_report(load_json(STATE_F, {"tasks": {}}), load_json(QUEUE_F))
        print(AUTO / "MORNING_REPORT.md")
