"""Lightweight retrieval (RAG-lite): pick runbooks whose keywords match the findings."""
from pathlib import Path


def _runbook_dir():
    here = Path(__file__).resolve()
    for candidate in (here.parents[3] / "runbooks", here.parents[1] / "runbooks"):
        if candidate.exists():
            return candidate
    return here.parents[1] / "runbooks"


def retrieve(issue_tags, top_n=2):
    scored = []
    for path in _runbook_dir().glob("*.md"):
        text = path.read_text()
        score = sum(text.lower().count(tag.lower()) for tag in issue_tags)
        if score:
            scored.append((score, path.name, text))
    scored.sort(reverse=True)
    return [{"name": n, "text": t} for _, n, t in scored[:top_n]]
