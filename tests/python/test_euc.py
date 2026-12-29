import sys
from datetime import datetime, timezone
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "src" / "function_app"))

from euc import ai, drift, runbooks  # noqa: E402

NOW = datetime(2026, 1, 10, tzinfo=timezone.utc)


def device(**kw):
    base = {
        "deviceName": "D1",
        "complianceState": "compliant",
        "lastSyncDateTime": "2026-01-09T00:00:00Z",
        "osVersion": "10.0.26100",
        "isEncrypted": True,
    }
    base.update(kw)
    return base


def test_healthy_device_has_no_findings():
    assert drift.analyze([device()], now=NOW) == []


def test_stale_device_is_flagged():
    f = drift.analyze([device(lastSyncDateTime="2025-12-01T00:00:00Z")], now=NOW)
    assert f[0]["issues"] == ["stale_sync"]


def test_bitlocker_off_is_high_severity():
    f = drift.analyze([device(isEncrypted=False)], now=NOW)
    assert f[0]["severity"] == "high"


def test_old_os_is_flagged():
    f = drift.analyze([device(osVersion="10.0.19045")], now=NOW)
    assert "os_outdated" in f[0]["issues"]


def test_runbook_retrieval_matches_tag():
    assert runbooks.retrieve(["stale_sync"])[0]["name"] == "stale-sync.md"


def test_ai_falls_back_when_disabled(monkeypatch):
    monkeypatch.setenv("LLM_PROVIDER", "none")
    out = ai.triage([{"deviceName": "D1", "issues": ["stale_sync"], "severity": "medium"}], [])
    assert "D1" in out


def test_save_file_writes_incident(tmp_path):
    from euc import tickets

    number, path = tickets.save_file({"summary": "s", "details": "d", "urgency": "1"}, tmp_path)
    assert number.startswith("INC-")
    assert Path(path).exists()
    assert '"summary": "s"' in Path(path).read_text()
