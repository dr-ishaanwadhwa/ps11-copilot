"""Canary tests for scripts/leak_scan.sh: it must fail closed and never log matched text."""
import os
import shutil
import stat
import subprocess
from pathlib import Path

import pytest

SCRIPT = Path(__file__).resolve().parents[1] / "scripts" / "leak_scan.sh"
BASH = shutil.which("bash")

pytestmark = pytest.mark.skipif(BASH is None, reason="bash not available")

# Built at runtime so no fake identifier sits in the repo as a literal.
EMAIL = "canary.user" + "@" + "example-canary.com"
PAN = "ABCDE" + "1234" + "F"
DENY_TERM = "zq" + "xcanaryterm" + "wv"


def run(target, env_extra=None, path=None, cwd=None):
    env = dict(os.environ)
    env.pop("LEAK_DENYLIST", None)
    env.update(env_extra or {})
    if path:
        env["PATH"] = path
    p = subprocess.run([BASH, str(SCRIPT), str(target)], capture_output=True, text=True, env=env, cwd=cwd)
    return p.returncode, p.stdout + p.stderr


@pytest.fixture
def clean(tmp_path):
    d = tmp_path / "docs"
    d.mkdir()
    (d / "a.md").write_text("Plain prose with 11,224 lines and nothing private.\n")
    return d


def test_clean_passes(clean):
    rc, out = run(clean)
    assert rc == 0 and "CLEAN" in out


def test_hit_fails_and_never_logs_text(clean):
    (clean / "b.md").write_text(f"x\nmail {EMAIL} and {PAN}\n")
    rc, out = run(clean)
    assert rc == 1
    assert "b.md:2" in out and "[email]" in out and "[pan]" in out
    assert EMAIL not in out and PAN not in out and "canary.user" not in out


def test_denylist_hit_logs_no_term_or_text(clean, tmp_path):
    (clean / "c.md").write_text(f"hello {DENY_TERM} there\n")
    dl = tmp_path / "deny.txt"
    dl.write_text(f"# c\n{DENY_TERM}\n")
    rc, out = run(clean, {"LEAK_DENYLIST": str(dl)})
    assert rc == 1 and "c.md:1" in out
    assert DENY_TERM not in out


def test_missing_and_empty_target_fail_closed(tmp_path):
    assert run(tmp_path / "nope")[0] == 2
    empty = tmp_path / "empty"
    empty.mkdir()
    assert run(empty)[0] == 2


def test_non_markdown_file_fails_closed(clean):
    (clean / "img.png").write_bytes(b"\x89PNG\x00\x01")
    assert run(clean)[0] == 2


def test_regex_metacharacters_in_denylist_are_literal(clean, tmp_path):
    dl = tmp_path / "deny.txt"
    dl.write_text("(unclosed\n")   # would be an invalid regex; as a literal it is fine
    rc, out = run(clean, {"LEAK_DENYLIST": str(dl)})
    assert rc == 0 and "1 entries checked, 0 matched" in out
    assert "(unclosed" not in out


def test_missing_empty_and_unreadable_denylist_fail_closed(clean, tmp_path):
    assert run(clean, {"LEAK_DENYLIST": str(tmp_path / "missing.txt")})[0] == 2
    empty = tmp_path / "empty.txt"
    empty.write_text("# only a comment\n\n")
    assert run(clean, {"LEAK_DENYLIST": str(empty)})[0] == 2
    locked = tmp_path / "locked.txt"
    locked.write_text("x\n")
    locked.chmod(0)
    try:
        if os.access(locked, os.R_OK):
            pytest.skip("running as a user that can read mode-000 files")
        assert run(clean, {"LEAK_DENYLIST": str(locked)})[0] == 2
    finally:
        locked.chmod(stat.S_IRUSR | stat.S_IWUSR)


def test_grep_error_is_not_reported_clean(clean, tmp_path):
    shim = tmp_path / "bin"
    shim.mkdir()
    g = shim / "grep"
    g.write_text("#!/bin/sh\nexit 2\n")
    g.chmod(0o755)
    base = os.environ["PATH"]
    rc, out = run(clean, path=f"{shim}:{base}")
    assert rc == 2 and "CLEAN" not in out


def test_nul_bearing_markdown_fails_closed(clean):
    (clean / "binary.md").write_bytes(b"\x00\n" + EMAIL.encode() + b"\n")
    rc, out = run(clean)
    assert rc == 2 and "CLEAN" not in out
    assert EMAIL not in out


def test_invalid_utf8_markdown_fails_closed(clean):
    (clean / "bad.md").write_bytes(b"caf\xe9 " + EMAIL.encode() + b"\n")
    rc, out = run(clean)
    assert rc == 2 and "CLEAN" not in out


def test_denylist_entries_are_literal_not_glob_or_regex(clean, tmp_path):
    work = tmp_path / "cwd"
    work.mkdir()
    # filenames that a glob-expanding loop would substitute for the entries
    (work / "zqxa").write_text("x")
    (work / "aaa").write_text("x")
    (clean / "d.md").write_text("nothing here but ab and zqxa\n")
    dl = tmp_path / "deny.txt"
    dl.write_text("*\n?\n[ab]\n.*\nzq[x]a\n")   # literal strings; none occur in d.md
    rc, out = run(clean, {"LEAK_DENYLIST": str(dl)}, cwd=work)
    assert rc == 0, out
    assert "5 entries checked, 0 matched" in out


def test_denylist_literal_bracket_entry_still_hits(clean, tmp_path):
    (clean / "e.md").write_text("see [ab] here\n")
    dl = tmp_path / "deny.txt"
    dl.write_text("[ab]\n")
    rc, out = run(clean, {"LEAK_DENYLIST": str(dl)})
    assert rc == 1 and "e.md:1" in out and "[ab]" not in out.replace("[denylist", "")
