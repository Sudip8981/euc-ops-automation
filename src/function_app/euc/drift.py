"""Endpoint configuration drift detection (pure logic, easy to unit test)."""
from datetime import datetime, timedelta, timezone


def _parse_time(value):
    return datetime.fromisoformat(value.replace("Z", "+00:00"))


def _version_tuple(version):
    return tuple(int(p) for p in version.split(".") if p.isdigit())


def analyze(devices, now=None, stale_days=7, min_os="10.0.22621"):
    """Return a list of findings, one per device that has at least one issue."""
    now = now or datetime.now(timezone.utc)
    findings = []
    for d in devices:
        issues = []
        last_sync = d.get("lastSyncDateTime")
        if not last_sync or _parse_time(last_sync) < now - timedelta(days=stale_days):
            issues.append("stale_sync")
        if d.get("complianceState") != "compliant":
            issues.append("noncompliant")
        if d.get("isEncrypted") is False:
            issues.append("bitlocker_off")
        if _version_tuple(d.get("osVersion", "0")) < _version_tuple(min_os):
            issues.append("os_outdated")
        if issues:
            severity = "high" if len(issues) >= 3 or "bitlocker_off" in issues else "medium"
            findings.append(
                {
                    "deviceName": d.get("deviceName", "unknown"),
                    "issues": issues,
                    "severity": severity,
                }
            )
    return findings
