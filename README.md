# EUC Ops Automation

Event-driven automation for Digital Workplace / End User Computing: detects Intune endpoint drift, uses AI to triage it with runbook context, and raises a ServiceNow incident. Everything is deployed with Infrastructure as Code through CI/CD with an approval gate.

```
Timer / HTTP Function (Python)
   |-- Microsoft Graph (Intune devices, managed identity)  [mock mode for demos]
   |-- drift detection -> runbook retrieval (RAG-lite) -> LLM triage (human approval required)
   v
Logic App (HTTP trigger, retry) --> ServiceNow incident (Table API)

Secrets: Azure Key Vault references (no secrets in code)
Deploy: GitHub Actions (OIDC) + Azure DevOps YAML | Bicep (ARM output) + Terraform
```

## What is in the repo
| Area | Where |
|---|---|
| Azure Function (Python), Graph, AI triage | `src/function_app` |
| Pester-tested PowerShell module, Intune remediation scripts | `powershell/` |
| Bicep (main stack), Terraform (shared RG/Key Vault), ARM via `bicep build` | `infra/` |
| GitHub Actions CI + gated deploy/rollback | `.github/workflows` |
| Azure DevOps multi-stage YAML + reusable template | `azure-pipelines.yml`, `pipelines/` |
| ServiceNow change request from pipeline | `scripts/servicenow_change.py` |
| Runbooks used as AI knowledge | `runbooks/` |

## Run locally
```
pip install pytest requests ruff
python -m pytest tests/python -q
Invoke-Pester -Path powershell/tests -CI
```

## Design decisions
- Managed identity + Key Vault references; GitHub OIDC (no stored cloud credentials).
- AI only recommends from approved runbooks; it never executes (human approval).
- AI failure never blocks incident creation (fallback summary); Logic App has retry; Function retries with backoff; audit logging.
- Production deploys need an environment approval; rollback = deploy an older ref.

Full build guide: `docs/STEPS.md`.
