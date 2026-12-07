"""Supply-chain invariants for asv_bench_mpi CI workflows and lockfiles."""

from __future__ import annotations

import re
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[1]
WORKFLOW_DIR = REPO_ROOT / ".github" / "workflows"
USES_RE = re.compile(r"^\s*(?:-\s*)?uses:\s*([^\s#]+)")
SHA_REF_RE = re.compile(r"^[^@\s]+@[0-9a-f]{40}$")


def test_pixi_lock_is_committed():
    lockfile = REPO_ROOT / "pixi.lock"
    assert lockfile.is_file()
    assert lockfile.stat().st_size > 0


def test_workflow_actions_are_sha_pinned_and_least_privilege():
    workflows = sorted(WORKFLOW_DIR.glob("*.yml"))
    assert workflows, "expected at least one workflow"
    for wf_path in workflows:
        text = wf_path.read_text(encoding="utf-8")
        assert "permissions:\n  contents: read" in text, wf_path
        assert "id-token: write" not in text, wf_path
        uses = [
            m.group(1).strip("'\"")
            for line in text.splitlines()
            if (m := USES_RE.match(line))
        ]
        assert uses, f"{wf_path.name} has no action uses:"
        for ref in uses:
            assert SHA_REF_RE.match(ref), (
                f"{wf_path.name} uses unpinned action {ref!r}"
            )


def test_mpip_workflow_uses_locked_pixi_and_uploads_provenance():
    text = (WORKFLOW_DIR / "mpip-e2e.yml").read_text(encoding="utf-8")
    assert "prefix-dev/setup-pixi@" in text
    assert "locked: true" in text
    assert "actions/upload-artifact@" in text
    assert "name: benchmark-environment" in text
