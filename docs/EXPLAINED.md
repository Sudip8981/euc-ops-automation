# EUC Ops Automation: what it is, why it exists, and what every step does

---
# PART 1 - The project

## The problem it solves
In a large company, thousands of laptops, kiosks and virtual desktops are managed through Intune. Devices constantly "drift" from the standard: they stop syncing, fall out of compliance, lose BitLocker encryption or miss Windows patches. Today this is usually handled **manually**: an engineer opens reports, spots problems, searches runbooks, and types a ServiceNow ticket. That is slow, inconsistent, and problems are often noticed only after users complain (you saw this in your own kiosk case: devices silently stopped processing policy and nobody knew until certificates were stale).

## What the project does (in one sentence)
Every day it automatically checks Intune devices for drift, uses AI to explain what is wrong and what the runbook says to do, and opens a ServiceNow incident with all that information, all deployed and updated through a secure, tested CI/CD pipeline.

## Flow
1. **Timer** fires at 06:00 daily (or you call the `/api/report` URL).
2. The **Function** gets the device list (Intune through Microsoft Graph, or sample data in demo mode).
3. **Drift rules** flag devices: no sync for 7+ days, non-compliant, BitLocker off, old Windows build.
4. It **retrieves matching runbooks** (your documented fix steps).
5. The **AI** reads findings + runbooks and writes a short triage summary and next steps (advice only, a human approves any action).
6. The Function calls a **Logic App**, which creates the **ServiceNow incident**.
7. An engineer opens one ticket that already says what is wrong, which devices, how severe, and what to do.

## Why it is useful (business value, use these words in the interview)
- **Proactive:** finds failures before users report them.
- **Faster resolution:** the ticket arrives pre-triaged with the fix steps, so less investigation time.
- **Consistent and auditable:** same rules every day, logged, tickets are the audit trail.
- **Safe AI:** AI only suggests from approved runbooks and never changes devices (human approval, which the job description asks for).
- **Safe delivery:** code and infrastructure changes are tested, reviewed, approved and reversible.
- **Measurable:** number of incidents raised, time to fix, drift trend can be reported.

## What the job description items it demonstrates
DevOps CI/CD, YAML, IaC (Terraform, ARM, Bicep), PowerShell and Pester, Python, Graph API, managed identity and Key Vault, Azure Functions and Logic Apps, ServiceNow integration (incident and change), AI-assisted triage, RAG-style retrieval, self-healing endpoint scripts, approvals and rollback.

---
# PART 2 - Technologies (what each is, in plain words)

| Technology | What it is | Why we use it here |
|---|---|---|
| **Git** | Version control: records every change to your files so you can see history, branch and undo. | Source of truth for code and infrastructure. |
| **GitHub** | Website that hosts Git repos, pull requests and automation. | Your public portfolio and where CI/CD runs. |
| **GitHub Actions** | Automation engine inside GitHub; runs jobs defined in YAML when something happens (push, PR, button). | Runs tests on every change and deploys to Azure. |
| **Azure DevOps Pipelines** | Microsoft's enterprise CI/CD service, also YAML-based. | The job description names it; many enterprises use it instead of GitHub Actions. |
| **YAML** | Human-readable config format (indentation based). | Pipelines are written in it. |
| **CI/CD** | Continuous Integration (auto test every change) / Continuous Delivery (auto deploy). | Makes releases fast, repeatable, safe. |
| **Infrastructure as Code (IaC)** | Describing cloud resources in files instead of clicking in the portal. | Rebuild the entire environment in minutes; changes are reviewed like code. |
| **Bicep** | Azure's modern IaC language (simple, compiles to ARM). | Defines the whole Azure stack. |
| **ARM templates** | Azure's native JSON deployment format. | Bicep compiles to it; CI produces `main.json`. |
| **Terraform** | Popular multi-cloud IaC tool (HashiCorp). | Small module to show you can use it; common in enterprises. |
| **Python** | General-purpose language. | Function logic, AI call, ServiceNow script, unit tests. |
| **pytest** | Python test framework. | Automated tests of drift logic. |
| **PowerShell** | Windows scripting and automation shell. | Endpoint module, remediation scripts, Graph permission script. |
| **Pester** | PowerShell test framework. | Tests for the module (in the job description). |
| **Microsoft Azure** | Microsoft's cloud. | Hosts everything. |
| **Azure Functions** | Serverless: run code on a trigger without managing servers, pay per run. | Runs the daily check. |
| **Azure Logic Apps** | Low-code workflow engine with built-in retries. | Receives the event and calls ServiceNow. |
| **Azure Key Vault** | Secure store for secrets. | Holds the ServiceNow password, AI key, Logic App URL. |
| **Managed identity** | Azure gives the app its own identity so it needs no password. | Function reads Key Vault and Graph without stored credentials. |
| **Microsoft Graph API** | Single REST API for Microsoft 365, Entra and Intune data. | Reads Intune device inventory. |
| **Microsoft Intune** | Cloud device management. | The system being monitored; the remediation scripts run through it. |
| **Azure Monitor / Application Insights** | Telemetry and logging for Azure resources. | Function logs and audit lines land here (you already know the KQL side). |
| **ServiceNow API** | REST API of the ITSM tool; the Table API creates records. | Creates incidents and change requests. |
| **LLM / Prompt engineering** | Large language model (GPT-style) guided by instructions. | Writes the triage summary; the system prompt restricts it to runbooks. |
| **RAG (retrieval-augmented generation)** | Fetch relevant documents first, then give them to the LLM. | We retrieve runbooks so answers are grounded, not invented. (Simple keyword version; production would use Azure AI Search.) |
| **OIDC federation** | Trust between GitHub and Azure so GitHub can log in with a short-lived token. | No Azure password stored in GitHub. |
| **Copilot Studio** | Microsoft's low-code AI agent builder. | Optional: a chat agent over the runbooks. |

---
# PART 3 - Every step: technology, why, what happens, expected outcome

### Phase 0 - Install tools
- **Tech:** winget (Windows package manager), Git, VS Code, Python, Azure CLI, PowerShell 7, Terraform.
- **Why:** these are the tools each later step needs.
- **What happens:** the tools are downloaded and installed.
- **Expected outcome:** each command prints a version number. If one fails, the later step using it will fail.

### Phase 1 - Code to GitHub
- **Tech:** Git, GitHub.
- **Why:** pipelines can only build what is in a repo; the repo is also your portfolio.
- **What happens:** `git init` makes a local history, `commit` snapshots the files, `push` uploads them.
- **Expected outcome:** files appear on GitHub and a CI run starts. (CI red at this stage is normal if secrets are not yet configured, although CI itself needs none.)

### Phase 1.5 - Local tests
- **Tech:** pytest, Pester, Python, PowerShell.
- **Why:** proves the logic works before anything touches the cloud (cheap, fast feedback).
- **What happens:** pytest runs 6 tests (healthy device passes, stale device flagged, BitLocker off is high severity, old OS flagged, runbook retrieval, AI fallback). Pester runs 5 (stale filter, compliance check, retry succeeds, retry gives up).
- **Expected outcome:** "6 passed" and "Passed: 5". The demo command lists LAPTOP-002 (non-compliant, no BitLocker, high) and KIOSK-017 (stale, old OS), because the sample data was built with those faults.

### Phase 2 - Azure setup
- **Tech:** Microsoft Azure, Azure CLI.
- **Why:** you need a subscription and a resource group (a folder that holds and bills all related resources, easy to delete at the end).
- **What happens:** `az login`, note subscription and tenant IDs, `az group create`.
- **Expected outcome:** an empty resource group `rg-euc-ops`.

### Phase 3 - ServiceNow instance
- **Tech:** ServiceNow Personal Developer Instance (free).
- **Why:** gives a real ITSM system with a real REST API to integrate with.
- **What happens:** you request an instance and note name, user, password.
- **Expected outcome:** you can open the Incidents list. Later your automation will add rows to it.

### Phase 4 - OIDC trust (passwordless deploy)
- **Tech:** Microsoft Entra ID (app registration), OIDC federated credential, Azure RBAC, Azure CLI.
- **Why:** storing an Azure password or key in GitHub is a security risk. With OIDC GitHub proves "I am repo X, environment production" and Azure issues a short-lived token.
- **What happens:** creates an app identity, a federated credential limited to your repo's `production` environment, and gives it Owner **only** on `rg-euc-ops` (Owner, not Contributor, because Bicep creates a role assignment for Key Vault).
- **Expected outcome:** you get a client ID. Anyone else's repo or branch cannot deploy to your Azure (least privilege).

### Phase 5 - GitHub secrets and approval gate
- **Tech:** GitHub Actions secrets/variables, GitHub Environments.
- **Why:** pipeline needs IDs and the ServiceNow password without putting them in code; the environment adds a human approval before production (change control).
- **What happens:** you store values and set yourself as required reviewer.
- **Expected outcome:** deployments will pause and wait for your approval.

### Phase 6 - Deploy (the main event)
- **Tech:** GitHub Actions (YAML), Bicep/ARM, Azure Functions, Logic Apps, Key Vault, Application Insights, Log Analytics, ServiceNow API.
- **Why:** one repeatable button does everything, with tests first.
- **What happens, in order:**
  1. **Test job** reuses `ci.yml`: ruff lint, pytest, PSScriptAnalyzer, Pester, Bicep to ARM build, Terraform fmt/validate. Failure here stops the release.
  2. **Approval** pause for you.
  3. **ServiceNow change** script creates a change request (dry-run if secrets absent): this is the "integrate pipeline with ServiceNow change management" requirement.
  4. **Login to Azure** with OIDC.
  5. **What-if** previews the resources that will be created/changed.
  6. **Infra deploy** builds: storage (function needs it), Log Analytics + Application Insights (logs), Key Vault + 3 secrets, Logic App, Function App with managed identity and permission to read Key Vault.
  7. **Package + deploy code**: zips the function with runbooks and sample data and uploads it.
  8. **Smoke test** calls the function and prints the result.
- **Expected outcome:** green run, resources in the portal, JSON in the smoke test. If you re-run it nothing breaks (idempotent), that is the benefit of IaC.

### Phase 7 - End-to-end proof
- **Tech:** Azure Functions, Logic Apps, Key Vault, ServiceNow.
- **Why:** to verify and collect screenshots.
- **What happens:** you open `/api/report`. The function reads sample devices, finds 2 drifted, retrieves runbooks, builds a payload, retries up to 3 times calling the Logic App URL (read from Key Vault via the reference). The Logic App calls ServiceNow with Basic auth and retry.
- **Expected outcome:** JSON with 2 findings and `incident_requested: true`; a Succeeded Logic App run; a new ServiceNow incident "[EUC drift] 2 device(s) need attention", urgency 1 (because LAPTOP-002 is high severity), with details and findings in the description. Key Vault shows the secrets and the Function shows `@Microsoft.KeyVault(...)` instead of real values.
- **Note:** every call creates a new incident, so don't hit the URL repeatedly (ticket spam).

### Phase 8 - AI triage
- **Tech:** LLM (GitHub Models, free), prompt engineering, RAG-lite, Key Vault.
- **Why:** turns raw findings into readable guidance, grounded in your runbooks to reduce hallucination.
- **What happens:** the token goes in `LLM_API_KEY`, which flows to Key Vault then the Function. The Function sends a system prompt ("only recommend runbook actions, never execute, human approves") plus findings and runbook text to the model.
- **Expected outcome:** the `triage` field and ServiceNow description contain a natural-language summary and next steps. If the AI call fails or the key is missing, a plain fallback summary is used and the incident is still created (AI must not be a single point of failure).

### Phase 9 - Real Intune data (optional)
- **Tech:** Microsoft Graph API, managed identity, Entra app roles, PowerShell.
- **Why:** replaces demo data with your real fleet, using a least-privilege read-only permission (`DeviceManagementManagedDevices.Read.All`) and no password.
- **What happens:** grant script assigns the Graph app role to the Function's identity; `USE_MOCK_DATA=false` switches the source; the code gets a token and pages through `managedDevices`.
- **Expected outcome:** findings reflect actual Intune devices. Requires an Intune tenant and an admin who can grant the role.

### Phase 10 - Azure DevOps pipeline
- **Tech:** Azure DevOps Pipelines (multi-stage YAML, templates, environments, variable groups, service connection with workload identity federation).
- **Why:** same CI/CD outcome on the other platform the job lists, and shows reusable YAML (`templates/test.yml`).
- **What happens:** Build stage runs the shared test template, builds ARM JSON and packages the function, publishes an artifact. Deploy stage (deployment job tied to environment `production`) waits for approval, creates the ServiceNow change, deploys infra and code with the service connection.
- **Expected outcome:** two stages; deploy pauses for approval; the same Azure stack is updated.

### Phase 11 - Terraform
- **Tech:** Terraform, azurerm provider, HCL.
- **Why:** demonstrates the second IaC tool; plan shows what would be created without changing anything.
- **What happens:** init downloads the provider, fmt formats, validate checks syntax, plan previews.
- **Expected outcome:** "Plan: 2 to add" (resource group + Key Vault). Apply is optional.

### Phase 12 - Self-healing scripts
- **Tech:** PowerShell, Intune Proactive Remediations (Scripts and remediations), Pester.
- **Why:** closes the loop: detection finds the issue, remediation fixes it on the endpoint with no ticket.
- **What happens:** Detect script exits 1 if the Windows Update service is disabled/missing; Remediate sets it to Manual and starts it. Intune runs them on a schedule on assigned devices.
- **Expected outcome:** in the Intune report devices show "With issues" then "Fixed". Locally, disable the service, run detect (exit 1), run remediate, run detect (exit 0).

### Phase 13 - Copilot Studio agent
- **Tech:** Copilot Studio, knowledge sources (RAG managed by the product).
- **Why:** shows the low-code agent approach next to your code-based approach.
- **What happens:** you upload runbooks as knowledge.
- **Expected outcome:** asking "device not synced 10 days" returns the stale-sync steps.

### Phase 14 and 15 - README and cleanup
- **Tech:** Markdown, Azure CLI.
- **Why:** README is what interviewers read; deleting the resource group stops costs.
- **Expected outcome:** polished repo with screenshots; zero Azure charges after deletion (Terraform plan creates nothing).

---
# PART 4 - How to explain it in the interview (60 seconds)
"I built an automation that finds Intune endpoint drift, triages it with AI grounded in our runbooks, and opens a ServiceNow incident. It runs on Azure Functions and Logic Apps, uses managed identity and Key Vault so there are no secrets in code, and is deployed with Bicep through GitHub Actions and Azure DevOps, with automated tests, a ServiceNow change request, an approval gate and rollback. AI only recommends; humans approve. I also added Intune remediation scripts for self-healing, Pester and pytest tests, and a Terraform module."

Likely follow-ups to prepare: why managed identity over secrets; why Logic App and Function both; what happens if the AI is down (fallback); how you would scale this (Azure AI Search for RAG, Durable Functions, dedupe incidents); how you'd stop duplicate tickets (query ServiceNow first or use correlation IDs, a good "next improvement" answer); how rollback works.

## Known limits (say these honestly)
- Retrieval is keyword-based, not vector search.
- No ticket de-duplication yet.
- Drift thresholds are fixed in code, not configurable.
- Demo mode uses sample data unless an Intune tenant is connected.
