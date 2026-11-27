#!/usr/bin/env bash
# Deterministic binary gate verifier: verify-gate.sh <planner|implementor|integrator|securator|commit|hash> [repo_dir]
# Exit 0 => PASS | Exit 1 => FAIL
set -euo pipefail

STAGE="${1:-}"
REPO_DIR="${2:-$(pwd)}"

if [ -z "$STAGE" ]; then
  echo "FAIL: usage: verify-gate <planner|implementor|integrator|securator|commit|hash> [repo_dir]" >&2
  exit 1
fi

python3 - "$STAGE" "$REPO_DIR" <<'PY'
import fnmatch
import hashlib
import json
import os
import re
import subprocess
import sys
import xml.etree.ElementTree as ET

stage = sys.argv[1]
repo = os.path.abspath(sys.argv[2])

def sh(cmd: list[str], check: bool = False) -> subprocess.CompletedProcess:
    return subprocess.run(cmd, cwd=repo, capture_output=True, text=True, check=check)

def fail(code: str, detail: str) -> None:
    print(f"FAIL [{stage.upper()}::{code}] {detail}")
    sys.exit(1)

def ok(detail: str) -> None:
    print(f"PASS [{stage.upper()}] {detail}")
    sys.exit(0)

IGNORED_PREFIXES = (".agents/", ".claude/", ".gemini/", "coverage/", "target/site/jacoco/", "build/reports/jacoco/")

def compute_tree_hash(only_prod_patterns: list[str] | None = None) -> str:
    h = hashlib.sha256()
    head = sh(["git", "rev-parse", "--verify", "HEAD"])
    if head.returncode == 0:
        h.update(b"HEAD:" + head.stdout.strip().encode() + b"\n")
    else:
        h.update(b"HEAD:UNBORN\n")
    status = sh(["git", "status", "--porcelain", "-uall", "--", ".", ":(exclude).agents"])
    lines = sorted(line for line in status.stdout.splitlines() if line.strip())
    for line in lines:
        rel = line[3:].split(" -> ")[-1].strip().strip('"')
        if rel.startswith(IGNORED_PREFIXES):
            continue
        if only_prod_patterns is not None and not any(
            fnmatch.fnmatch(rel, p) or rel == p for p in only_prod_patterns
        ):
            continue
        h.update(line.encode() + b"\n")
        full = os.path.join(repo, rel)
        if os.path.isfile(full):
            h.update(hashlib.sha256(open(full, "rb").read()).hexdigest().encode() + b"\n")
    return h.hexdigest()

if stage == "hash":
    print(compute_tree_hash())
    sys.exit(0)

active_file = os.path.join(repo, ".agents", "pipeline", "ACTIVE")
if not os.path.isfile(active_file):
    fail("NO_ACTIVE_PIPELINE", "Missing .agents/pipeline/ACTIVE")

feature_id = open(active_file, encoding="utf-8").read().strip()
pipe_dir = os.path.join(repo, ".agents", "pipeline", feature_id)
state_file = os.path.join(pipe_dir, "state.json")
if not os.path.isfile(state_file):
    fail("MISSING_STATE", f"Missing {state_file}")
state = json.load(open(state_file, encoding="utf-8"))

env_cfg_path = os.path.join(repo, ".agents", "pipeline.env.json")
env_cfg = json.load(open(env_cfg_path, encoding="utf-8")) if os.path.isfile(env_cfg_path) else {}

branch = sh(["git", "branch", "--show-current"]).stdout.strip()
if branch in {"main", "master", "dev"}:
    fail("PROTECTED_BRANCH", f"Active branch is '{branch}'. Create a feature/bugfix branch first.")

def changed_repo_files() -> list[str]:
    st = sh(["git", "status", "--porcelain", "-uall", "--", ".", ":(exclude).agents"])
    files = []
    for line in st.stdout.splitlines():
        if not line.strip():
            continue
        rel = line[3:].split(" -> ")[-1].strip().strip('"')
        if not rel.startswith(IGNORED_PREFIXES):
            files.append(rel)
    return sorted(set(files))

def load_json(name: str) -> dict:
    p = os.path.join(pipe_dir, name)
    if not os.path.isfile(p):
        fail("MISSING_ARTIFACT", f"Required artifact missing: .agents/pipeline/{feature_id}/{name}")
    try:
        return json.load(open(p, encoding="utf-8"))
    except Exception as exc:
        fail("INVALID_JSON", f"{name} is not valid JSON: {exc}")

# ==================== GATE 1: PLANNER ====================
if stage == "planner":
    spec = load_json("01-spec.json")
    md_path = os.path.join(pipe_dir, "01-spec.md")
    if not os.path.isfile(md_path) or os.path.getsize(md_path) < 80:
        fail("EMPTY_SPEC_MD", "01-spec.md is missing or trivially short.")

    baseline = state.get("baseline_tree_hash", "")
    if baseline and compute_tree_hash() != baseline:
        fail("REPO_MUTATED_BY_PLANNER", "Planner modified repository files outside .agents/pipeline/.")

    valid_stacks = {"java-maven", "java-gradle", "elixir-mix", "node-ts", "flutter-dart", "static-web"}
    if spec.get("stack") not in valid_stacks:
        fail("INVALID_STACK", f"stack must be one of {sorted(valid_stacks)}")

    reqs = spec.get("parent_requirements") or []
    if not reqs or any(r.get("status") != "MAPPED" for r in reqs):
        fail("UNMAPPED_PARENT_REQ", "parent_requirements must be non-empty and 100% MAPPED.")

    claims = spec.get("epistemic_claims") or []
    if not claims:
        fail("NO_EPISTEMIC_CLAIMS", "epistemic_claims cannot be empty.")
    for c in claims:
        st = c.get("status")
        if st in {"UNKNOWN", "UNVERIFIED"}:
            fail("UNRESOLVED_CLAIM", f"Claim '{c.get('claim')}' is {st}. Escalate to user before implementation.")
        ev = c.get("evidence", "")
        file_part = ev.split(":")[0]
        if file_part and not file_part.startswith("origin/") and not os.path.exists(os.path.join(repo, file_part)):
            fail("HALLUCINATED_EVIDENCE_PATH", f"Cited evidence file does not exist: {file_part}")

    prod_paths = spec.get("allowed_prod_paths") or []
    test_paths = spec.get("allowed_test_paths") or []
    if not prod_paths or (spec["stack"] != "static-web" and not test_paths):
        fail("MISSING_ALLOWED_PATHS", "allowed_prod_paths and allowed_test_paths must be declared.")

    matrix = spec.get("unit_test_matrix") or []
    req_ids = {r["id"] for r in reqs}
    covered_ids = {tc.get("ac_ref") for tc in matrix}
    if spec["stack"] != "static-web" and not req_ids.issubset(covered_ids):
        fail("AC_WITHOUT_TEST", f"ACs missing from unit_test_matrix: {sorted(req_ids - covered_ids)}")

    ok(f"Spec verified: {len(reqs)} ACs, {len(matrix)} TCs, {len(claims)} verified claims.")

# ==================== GATE 2: IMPLEMENTOR ====================
if stage == "implementor":
    spec = load_json("01-spec.json")
    rep = load_json("02-impl-report.json")
    if rep.get("status") != "PASS":
        fail("REPORT_NOT_PASS", f"02-impl-report.json status={rep.get('status')} escalation={rep.get('escalation')}")

    for log_name in ("02-red.log", "02-green.log"):
        lp = os.path.join(pipe_dir, log_name)
        if not os.path.isfile(lp) or os.path.getsize(lp) < 20:
            fail("MISSING_TDD_LOG", f"{log_name} missing or empty.")

    red_txt = open(os.path.join(pipe_dir, "02-red.log"), encoding="utf-8", errors="ignore").read()
    if spec["stack"] != "static-web" and not re.search(r"(FAIL|ERROR|error:|AssertionError|Failures:\s*[1-9])", red_txt, re.I):
        fail("FAKE_RED_PHASE", "02-red.log contains no failure/compilation-error markers proving Red Phase ran first.")

    allowed = (spec.get("allowed_prod_paths") or []) + (spec.get("allowed_test_paths") or [])
    dirty = changed_repo_files()
    if not dirty:
        fail("NO_CHANGES", "No repository files were modified by Implementor.")
    outside = [f for f in dirty if not any(fnmatch.fnmatch(f, p) or f == p for p in allowed)]
    if outside:
        fail("SCOPE_BREACH", f"Files modified outside 01-spec.json allowed_*_paths: {outside}")

    test_pats = spec.get("allowed_test_paths") or []
    test_files = [f for f in dirty if any(fnmatch.fnmatch(f, p) or f == p for p in test_pats)]
    combined_tests = ""
    skip_re = re.compile(r"(@Disabled\b|@Ignore\b|\b(it|describe|test)\.skip\s*\(|\bx(it|describe|test)\s*\(|@tag\s+:skip)")
    for tf in test_files:
        full_tf = os.path.join(repo, tf)
        if os.path.isfile(full_tf):
            body = open(full_tf, encoding="utf-8", errors="ignore").read()
            if skip_re.search(body):
                fail("SKIPPED_TEST_DETECTED", f"Forbidden test-skip annotation/call in {tf}")
            combined_tests += "\n" + body

    for tc in spec.get("unit_test_matrix") or []:
        sym = tc.get("test_symbol", "")
        if sym and sym not in combined_tests:
            fail("MISSING_TC_SYMBOL", f"Test symbol '{sym}' ({tc.get('tc_id')}) not found in modified test files.")

    stack = spec["stack"]
    default_cmds = {
        "java-maven": "./mvnw test jacoco:report" if os.path.exists(os.path.join(repo, "mvnw")) else "mvn test jacoco:report",
        "java-gradle": "./gradlew test jacocoTestReport",
        "elixir-mix": "mix test --cover",
        "node-ts": "npm test -- --run",
        "flutter-dart": "flutter test --coverage",
        "static-web": "true",
    }
    unit_cmd = env_cfg.get("unit_cmd") or default_cmds[stack]
    run_res = subprocess.run(unit_cmd, shell=True, cwd=repo, capture_output=True, text=True)
    if run_res.returncode != 0:
        fail("UNIT_TESTS_FAILED", f"Command '{unit_cmd}' exited {run_res.returncode}:\n{run_res.stdout[-800:]}\n{run_res.stderr[-800:]}")

    min_cov = float(env_cfg.get("min_coverage", 0.0 if stack == "static-web" else 90.0))
    measured_cov = None
    jacoco_xml = next(
        (
            p
            for p in (
                os.path.join(repo, "target", "site", "jacoco", "jacoco.xml"),
                os.path.join(repo, "build", "reports", "jacoco", "test", "jacocoTestReport.xml"),
            )
            if os.path.isfile(p)
        ),
        None,
    )
    cov_summary = os.path.join(repo, "coverage", "coverage-summary.json")
    lcov_path = os.path.join(repo, "coverage", "lcov.info")

    if jacoco_xml:
        root = ET.parse(jacoco_xml).getroot()
        changed_basenames = {os.path.basename(f) for f in dirty if f.endswith(".java") and "src/main/" in f}
        covered = missed = 0
        for sf in root.findall(".//sourcefile"):
            if sf.attrib.get("name") in changed_basenames:
                for cnt in sf.findall("counter"):
                    if cnt.attrib.get("type") == "LINE":
                        covered += int(cnt.attrib["covered"])
                        missed += int(cnt.attrib["missed"])
        if covered + missed > 0:
            measured_cov = (covered * 100.0) / (covered + missed)
    elif os.path.isfile(cov_summary):
        data = json.load(open(cov_summary, encoding="utf-8"))
        measured_cov = float(data.get("total", {}).get("lines", {}).get("pct", 0.0))
    elif os.path.isfile(lcov_path):
        lf = lh = 0
        for line in open(lcov_path, encoding="utf-8", errors="ignore"):
            if line.startswith("LF:"):
                lf += int(line.split(":")[1])
            elif line.startswith("LH:"):
                lh += int(line.split(":")[1])
        if lf > 0:
            measured_cov = (lh * 100.0) / lf
    elif min_cov > 0:
        measured_cov = float(rep.get("coverage_pct", 0.0))

    if min_cov > 0 and measured_cov is not None and measured_cov < min_cov:
        fail("LOW_COVERAGE", f"Coverage {measured_cov:.1f}% is below mandatory {min_cov:.1f}% threshold.")

    ok(f"Unit suite green ({unit_cmd}); coverage={measured_cov if measured_cov is not None else 'N/A'}%.")

# ==================== GATE 3: INTEGRATOR ====================
if stage == "integrator":
    spec = load_json("01-spec.json")
    rep = load_json("03-integration-report.json")
    if rep.get("status") != "PASS":
        fail("INTEGRATION_FAILED", f"03-integration-report.json status=FAIL diagnostics={rep.get('diagnostics')}")

    expected_prod_hash = state.get("implementor_prod_hash", "")
    actual_prod_hash = compute_tree_hash(spec.get("allowed_prod_paths") or [])
    if expected_prod_hash and actual_prod_hash != expected_prod_hash:
        fail("PROD_MUTATED_BY_INTEGRATOR", "Integrator modified production source files; return to Implementor instead.")

    for f in changed_repo_files():
        full = os.path.join(repo, f)
        if not os.path.isfile(full):
            continue
        txt = open(full, encoding="utf-8", errors="ignore").read()
        if f.endswith(".java") and "EnumType.ORDINAL" in txt:
            fail("ENUM_ORDINAL", f"Forbidden @Enumerated(EnumType.ORDINAL) in {f}")
        if ("liquibase" in f.lower() or "changelog" in f.lower()) and f.endswith(".xml"):
            if "<changeSet" in txt and ("<rollback" not in txt or "<preConditions" not in txt):
                fail("UNSAFE_MIGRATION", f"Liquibase migration {f} lacks <preConditions> or <rollback>.")

    stack = spec["stack"]
    default_it_cmds = {
        "java-maven": "./mvnw verify" if os.path.exists(os.path.join(repo, "mvnw")) else "mvn verify",
        "java-gradle": "./gradlew check",
        "elixir-mix": "mix compile --warnings-as-errors && mix test",
        "node-ts": "npm run build",
        "flutter-dart": "flutter analyze && flutter test",
        "static-web": "true",
    }
    it_cmd = env_cfg.get("integration_cmd") or default_it_cmds[stack]
    run_res = subprocess.run(it_cmd, shell=True, cwd=repo, capture_output=True, text=True)
    if run_res.returncode != 0:
        fail("BUILD_OR_IT_FAILED", f"Command '{it_cmd}' exited {run_res.returncode}:\n{run_res.stdout[-800:]}\n{run_res.stderr[-800:]}")

    ok(f"Full build, migrations, and integration verified ({it_cmd}).")

# ==================== GATE 4: SECURATOR ====================
if stage == "securator":
    spec = load_json("01-spec.json")
    audit = load_json("04-security-audit.json")
    md_path = os.path.join(pipe_dir, "04-security-audit.md")
    if not os.path.isfile(md_path) or os.path.getsize(md_path) < 80:
        fail("EMPTY_AUDIT_MD", "04-security-audit.md missing or trivially short.")

    if audit.get("verdict") != "PASS":
        fail("AUDIT_VERDICT_FAIL", f"Securator verdict is '{audit.get('verdict')}' (must be strictly 'PASS').")

    required_vectors = {
        "auth_rbac",
        "data_pii_secrets",
        "injection_xss_csrf",
        "concurrency_races_null_guards",
        "db_n_plus_one_locking",
        "spec_invariant_compliance",
    }
    vectors = audit.get("vectors") or {}
    for v in required_vectors:
        if vectors.get(v) != "PASS":
            fail("VECTOR_NOT_PASS", f"Audit vector '{v}' is '{vectors.get(v)}'.")

    crit = [f for f in (audit.get("findings") or []) if f.get("severity") == "CRITICAL"]
    if crit:
        fail("CRITICAL_FINDINGS_OPEN", f"{len(crit)} CRITICAL findings remain open.")

    actual_hash = compute_tree_hash()
    if audit.get("audited_tree_hash") != actual_hash:
        fail("STALE_AUDIT_HASH", f"audited_tree_hash ({audit.get('audited_tree_hash')}) != workspace hash ({actual_hash}).")

    diff_out = sh(["git", "diff", "HEAD", "--unified=0", "--", ".", ":(exclude).agents"]).stdout
    secret_re = re.compile(r"(AKIA[0-9A-Z]{16}|-----BEGIN [A-Z ]*PRIVATE KEY-----|ghp_[A-Za-z0-9]{30,})")
    if secret_re.search(diff_out):
        fail("SECRET_LEAK", "Hardcoded credential/key pattern detected in git diff.")

    prod_pats = spec.get("allowed_prod_paths") or []
    for f in changed_repo_files():
        if not any(fnmatch.fnmatch(f, p) or f == p for p in prod_pats):
            continue
        full = os.path.join(repo, f)
        if not os.path.isfile(full):
            continue
        txt = open(full, encoding="utf-8", errors="ignore").read()
        if f.endswith(".java"):
            if "System.out.print" in txt or "e.printStackTrace(" in txt:
                fail("DEBUG_LEAK", f"System.out / printStackTrace left in production file {f}")
            if "MDC.put(" in txt and "MDC.clear()" not in txt:
                fail("MDC_LEAK", f"MDC.put without MDC.clear() in {f}")
        if f.endswith((".ts", ".js", ".vue")) and re.search(r"\b(console\.log|debugger)\b", txt):
            fail("DEBUG_LEAK", f"console.log / debugger left in production file {f}")
        for m in re.finditer(r"//\s*TODO\b(.*)$", txt, re.M):
            if not re.search(r"[A-Z]{2,10}-\d+", m.group(1)):
                fail("UNTICKETED_TODO", f"TODO without ticket key in {f}: {m.group(0).strip()}")

    ok(f"Adversarial audit PASS locked to tree_hash {actual_hash[:12]}.")

# ==================== GATE 5: COMMIT (RELEASE LOCK) ====================
if stage == "commit":
    gates = state.get("gates") or {}
    for g in ("planner", "implementor", "integrator", "securator"):
        if gates.get(g) != "PASS":
            fail("INCOMPLETE_PIPELINE", f"Stage '{g}' has not passed verify-gate (current={gates.get(g)}).")

    locked = state.get("locked_tree_hash", "")
    actual = compute_tree_hash()
    if not locked or actual != locked:
        fail("TREE_DRIFT_AFTER_AUDIT", f"Workspace changed after Securator sign-off ({actual[:12]} != {locked[:12]}). Re-run integrator & securator.")

    staged = sh(["git", "diff", "--cached", "--name-only"]).stdout.splitlines()
    is_harness_repo = os.path.basename(repo) == "araucaria-skills"
    bad_staged = [
        s for s in staged
        if s.startswith((".agents/", ".claude/", ".gemini/"))
        or (not is_harness_repo and s.endswith("SKILL.md"))
    ]
    if bad_staged:
        fail("FORBIDDEN_STAGED_FILES", f"Agent internals staged for commit: {bad_staged}")

    ok(f"Release lock verified for {feature_id} ({actual[:12]}).")

fail("UNKNOWN_STAGE", f"Unknown stage '{stage}'")
PY
