import json
import logging
import os
import time

import azure.functions as func
import requests
from euc import ai, drift, graph, runbooks

app = func.FunctionApp()
logger = logging.getLogger(__name__)


def _post_with_retry(url, payload, attempts=3):
    for i in range(attempts):
        try:
            resp = requests.post(url, json=payload, timeout=30)
            resp.raise_for_status()
            return True
        except requests.RequestException as exc:
            logger.warning("Logic App call failed (attempt %s/%s): %s", i + 1, attempts, exc)
            time.sleep(2**i)
    return False


def run_report():
    findings = drift.analyze(graph.get_devices())
    logger.info("AUDIT drift run complete: %s finding(s)", len(findings))
    if not findings:
        return {"findings": [], "incident_requested": False}

    tags = {i for f in findings for i in f["issues"]}
    summary = ai.triage(findings, runbooks.retrieve(tags))
    payload = {
        "summary": f"[EUC drift] {len(findings)} device(s) need attention",
        "details": f"{summary}\n\nFindings: {json.dumps(findings)}",
        "urgency": "1" if any(f["severity"] == "high" for f in findings) else "2",
    }
    url = os.getenv("LOGIC_APP_URL")
    sent = _post_with_retry(url, payload) if url else False
    return {"findings": findings, "incident_requested": sent, "triage": summary}


@app.timer_trigger(schedule="0 0 6 * * *", arg_name="timer", run_on_startup=False)
def daily_drift_report(timer: func.TimerRequest) -> None:
    run_report()


@app.route(route="report", auth_level=func.AuthLevel.FUNCTION)
def report(req: func.HttpRequest) -> func.HttpResponse:
    return func.HttpResponse(json.dumps(run_report(), indent=2), mimetype="application/json")
