"""AI-assisted triage. Providers: github (free GitHub Models), azure (Azure OpenAI), none."""
import os

import requests

SYSTEM_PROMPT = (
    "You are an Endpoint (EUC) engineering assistant. Given device drift findings and "
    "runbook excerpts, write a short triage summary and recommended next steps. "
    "Only recommend actions found in the runbooks. Never execute anything: a human "
    "must approve every remediation."
)


def _fallback(findings):
    names = ", ".join(f["deviceName"] for f in findings)
    return f"{len(findings)} device(s) drifted ({names}). Follow the attached runbooks. (AI disabled)"


def triage(findings, runbooks):
    provider = os.getenv("LLM_PROVIDER", "none").lower()
    key = os.getenv("LLM_API_KEY")
    if provider == "none" or not key:
        return _fallback(findings)

    user_msg = f"Findings: {findings}\n\nRunbooks:\n" + "\n---\n".join(r["text"] for r in runbooks)
    messages = [
        {"role": "system", "content": SYSTEM_PROMPT},
        {"role": "user", "content": user_msg},
    ]
    try:
        if provider == "azure":
            url = (
                f"{os.environ['LLM_ENDPOINT'].rstrip('/')}/openai/deployments/"
                f"{os.environ['LLM_MODEL']}/chat/completions?api-version=2024-06-01"
            )
            headers, body = {"api-key": key}, {"messages": messages}
        else:  # github models
            url = "https://models.github.ai/inference/chat/completions"
            headers = {"Authorization": f"Bearer {key}"}
            body = {"model": os.getenv("LLM_MODEL", "openai/gpt-4o-mini"), "messages": messages}
        resp = requests.post(url, headers=headers, json=body, timeout=60)
        resp.raise_for_status()
        return resp.json()["choices"][0]["message"]["content"]
    except (requests.RequestException, KeyError, TypeError, ValueError):
        return _fallback(findings)
