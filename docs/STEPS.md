# STEP-BY-STEP GUIDE (beginner friendly)

Follow in order. Don't skip. Each step says what you should see when it works.
Replace `YOURNAME` with your GitHub username everywhere. Use **PowerShell** on Windows.

---
## PHASE 0 - Install tools (30 min)
```powershell
winget install --id Git.Git -e
winget install --id Microsoft.VisualStudioCode -e
winget install --id Python.Python.3.11 -e
winget install --id Microsoft.AzureCLI -e
winget install --id Microsoft.PowerShell -e
winget install --id Hashicorp.Terraform -e
```
Close and reopen PowerShell. Check: `git --version`, `python --version`, `az --version`, `terraform -version` all print a version.

## PHASE 1 - Put the code on GitHub (20 min)
1. Go to github.com > **New repository** > name `euc-ops-automation` > Public > **no** README > Create.
2. Copy the whole `euc-ops-automation` folder you were given into e.g. `C:\work\euc-ops-automation`.
3. Run:
```powershell
cd C:\work\euc-ops-automation
git init -b main
git add .
git commit -m "Initial commit"
git remote add origin https://github.com/YOURNAME/euc-ops-automation.git
git push -u origin main
```
**You should see:** files on GitHub. The **Actions** tab shows a "CI" run (it may be red until Phase 1.5).

### 1.5 Run tests on your PC
```powershell
pip install pytest requests ruff
python -m pytest tests/python -q          # expect: 6 passed
Install-Module Pester -Force -Scope CurrentUser
Invoke-Pester -Path powershell/tests -CI  # expect: Passed: 5
```
Quick demo of the drift logic:
```powershell
cd src\function_app
python -c "import json;from euc import graph,drift;print(json.dumps(drift.analyze(graph.get_devices()),indent=1))"
cd ..\..
```
**You should see:** LAPTOP-002 and KIOSK-017 flagged.

Good practice (shows branching strategy): from now on make changes on a branch (`git checkout -b feature/x`), push, open a Pull Request. CI runs on every PR.

## PHASE 2 - Azure setup (20 min)
You need an Azure subscription (free trial works, or your Visual Studio / MSDN credit).
```powershell
az login
az account show --query "{sub:id, tenant:tenantId}" -o json     # note both values
$SUB    = "<paste sub id>"
$TENANT = "<paste tenant id>"
az group create -n rg-euc-ops -l eastus
```
If later you get a quota error for Consumption (Y1) in eastus, delete the group and recreate with `-l westeurope` or `centralus`.

## PHASE 3 - ServiceNow free instance (15 min)
**Holiday note:** ServiceNow paused new free instances over the holidays. If the **Request Instance** button is greyed out, SKIP this phase and use the demo webhook below. Everything else works the same.

**Demo mode (no ServiceNow, no website needed):** the Function saves each incident as a JSON file with an ID like `INC-20261229-B0A2D9`.

*A. On your laptop (fastest, do this first):*
```powershell
cd C:\work\euc-ops-automation
pip install azure-functions azure-storage-blob requests
python scripts\run_local.py
dir incidents
type incidents\*.json
```
You see the incident ID, summary, urgency and the AI triage text in the `incidents` folder.

*B. In Azure (after Phase 6 deploy):* leave `SN_*` secrets out. The Function saves the file in the storage account, container `incidents`. Download it:
```powershell
$ST = az storage account list -g rg-euc-ops --query "[0].name" -o tsv
az storage blob list --account-name $ST -c incidents --auth-mode login -o table
az storage blob download --account-name $ST -c incidents -n INC-XXXX.json -f incident.json --auth-mode login
type incident.json
```
(Replace `INC-XXXX.json` with a name from the list. If `--auth-mode login` is denied, use `--auth-mode key`.)

**Old webhook option (ignore it; the file-based demo above replaces it):**
1. Open **https://webhook.site**. It shows a unique URL like `https://webhook.site/xxxxxxxx-...`. Copy it. Keep the tab open: incidents will appear there.
2. In Phase 5 add the secret `DEMO_WEBHOOK_URL` = that URL, and leave `SN_INSTANCE`, `SN_USER`, `SN_PASSWORD` out.
3. In Phase 7, instead of the ServiceNow Incidents list, check the webhook.site tab: you will see the incident JSON (short_description, description, urgency) arrive.

**With ServiceNow (when you have an instance):**
1. Go to **developer.servicenow.com**, sign up (free), click **Request Instance** in the top bar.
2. Note the instance name (e.g. `dev123456` from `https://dev123456.service-now.com`), username `admin`, and the password (click the user icon > **Manage instance password**).
3. Open the instance, search **Incidents** in the left filter, confirm you can see the list. (PDI sleeps after inactivity: if it asks, wake it.)
Later, add the 3 `SN_*` secrets and re-run Deploy: the Logic App switches to ServiceNow automatically.

## PHASE 4 - Let GitHub deploy to Azure without passwords (OIDC) (20 min)
```powershell
$APP = az ad app create --display-name "euc-ops-github" --query appId -o tsv
az ad sp create --id $APP | Out-Null

# trust ONLY your repo's "production" environment
$cred = @{ name="github-prod"; issuer="https://token.actions.githubusercontent.com";
  subject="repo:YOURNAME/euc-ops-automation:environment:production";
  audiences=@("api://AzureADTokenExchange") } | ConvertTo-Json -Compress
$cred | Out-File cred.json -Encoding ascii
az ad app federated-credential create --id $APP --parameters "@cred.json"
Remove-Item cred.json

# Owner on the resource group only (needed because Bicep creates a role assignment)
az role assignment create --assignee $APP --role Owner --scope "/subscriptions/$SUB/resourceGroups/rg-euc-ops"
$APP    # copy this value
```

## PHASE 5 - GitHub secrets and approval gate (10 min)
Repo > **Settings > Secrets and variables > Actions**.
**Secrets** (New repository secret): 
| Name | Value |
|---|---|
| AZURE_CLIENT_ID | the `$APP` value |
| AZURE_TENANT_ID | `$TENANT` |
| AZURE_SUBSCRIPTION_ID | `$SUB` |
| SN_INSTANCE | e.g. `dev123456` |
| SN_USER | `admin` |
| SN_PASSWORD | your ServiceNow password |
| DEMO_WEBHOOK_URL | only if you have no ServiceNow: your webhook.site URL (then skip the 3 SN_* rows) |
| LLM_API_KEY | leave out for now (Phase 8) |

**Variables** tab: `RESOURCE_GROUP` = `rg-euc-ops`, `PREFIX` = `eucops` (3-8 lowercase letters/digits).

**Settings > Environments > New environment** `production` > tick **Required reviewers** > add yourself > Save. (This is your release approval gate.)
Note: `LLM_API_KEY` missing makes the workflow pass an empty value; that is fine.

## PHASE 6 - Deploy (15 min)
1. Repo > **Actions > Deploy > Run workflow** (ref `main`).
2. It runs tests, then **waits for your approval**: click **Review deployments > production > Approve**.
3. Steps: ServiceNow change (dry-run unless secrets set; with secrets it creates a real change request), what-if preview, infra deploy, code deploy, smoke test.

**You should see:** green run. Smoke test prints JSON with `findings`.
Azure portal > `rg-euc-ops`: Function App, Logic App, Key Vault, Storage, Log Analytics, App Insights.

**If it fails:**
- *"No quota / Y1 not allowed"*: recreate the RG in another region (Phase 2), rerun.
- *"AuthorizationFailed"*: Phase 4 role assignment missing or wrong RG name.
- *Federated credential error*: the environment name must be exactly `production` and repo name exact.
- Smoke test 404/timeout: wait 2 minutes, re-run the workflow.

## PHASE 7 - Prove it works end to end (10 min)
1. Portal > Function App > **Functions > report > Get function URL**, open it in a browser (or `curl`).
2. You get JSON with 2 findings and `"incident_requested": true`.
3. Portal > Logic App `eucops-create-incident` > **Run history**: a Succeeded run.
4. ServiceNow > **Incidents**: new incident "[EUC drift] 2 device(s) need attention". (Demo mode: the same JSON appears on your webhook.site page.)
5. Portal > Key Vault > **Secrets**: `servicenow-password`, `llm-api-key`, `logicapp-url`. Function App > **Environment variables** shows `@Microsoft.KeyVault(...)` references = no secrets in code.
6. **Take screenshots** of each for your README.

## PHASE 8 - Turn on AI triage (free) (10 min)
1. GitHub > profile > **Settings > Developer settings > Personal access tokens > Fine-grained** > create token with permission **Models: read**.
2. Add it as repo secret `LLM_API_KEY`. Re-run the Deploy workflow.
3. Call the `/api/report` URL again: `triage` now contains an AI-written summary using your runbooks. (Prompt rules: only runbook actions, human must approve.)
If you have Azure OpenAI access, set app settings `LLM_PROVIDER=azure`, `LLM_ENDPOINT`, `LLM_MODEL` (deployment name) instead.

## PHASE 9 - Real Intune data with Microsoft Graph (optional, needs an Intune tenant)
```powershell
$principal = az deployment group show -g rg-euc-ops -n main --query properties.outputs.functionPrincipalId.value -o tsv
.\scripts\grant-graph-permission.ps1 -FunctionPrincipalId $principal
az functionapp config appsettings set -g rg-euc-ops -n <function app name> --settings USE_MOCK_DATA=false
```
(The deployment name may differ; check Portal > resource group > Deployments.) Read-only permission, managed identity, no secret. If you have no Intune tenant, skip: say in the interview that mock mode exists for demos/tests and Graph mode is implemented.

## PHASE 10 - Azure DevOps pipeline (45 min)
1. dev.azure.com > create an organization and a project `euc-ops`.
2. **Repos > Import** your GitHub repo URL (or push to it as a second remote).
3. **Project settings > Service connections > New > Azure Resource Manager > Workload identity federation (automatic)** > pick `rg-euc-ops` subscription/RG. Name it `sc-euc-ops`.
4. **Pipelines > Library > + Variable group** `euc-ops-vars` with: `SN_INSTANCE`, `SN_USER`, `SN_PASSWORD` (lock icon = secret), `PREFIX=eucops`, `RESOURCE_GROUP=rg-euc-ops`, `SERVICE_CONNECTION=sc-euc-ops`.
5. **Pipelines > Environments > New** `production` > **Approvals and checks > Approvals** > add yourself.
6. **Pipelines > New pipeline > Azure Repos Git > existing YAML > /azure-pipelines.yml > Run**. Authorize the variable group when asked.
**You should see:** Build stage (tests, ARM build, package), then Deploy waiting for approval.
Free-tier note: new orgs may need to request free parallelism (form linked in the error) - can take 2-3 days, so start this early; GitHub Actions already proves the CI/CD skill if it's delayed.

## PHASE 11 - Terraform (15 min)
```powershell
cd infra\terraform
terraform init
terraform fmt
terraform validate
terraform plan -var "subscription_id=$SUB"
cd ..\..
```
Plan only (apply optional). CI already runs fmt/validate. Commit any formatting changes.
ARM: CI converts Bicep to `main.json` (ARM) and uploads it as an artifact - mention this.

## PHASE 12 - Self-healing endpoint scripts (15 min)
`powershell/remediation/` is an Intune **Proactive Remediation** pair (detect + remediate Windows Update service). To demo: Intune > Devices > Scripts and remediations > Create > upload both scripts > assign to a test group. If you have no tenant, run them locally in an admin PowerShell and show Pester tests for the module.

## PHASE 13 - Copilot Studio agent (optional, 30 min)
copilotstudio.microsoft.com > Create agent > "EUC Helper" > Knowledge > upload the 3 files in `runbooks/` > test: "A device has not synced for 10 days, what do I do?". Screenshot it.

## PHASE 14 - Finish the README (30 min)
Edit `README.md`: add your screenshots, an architecture diagram (below, already in the file), and the "What I learned" bullets. Commit via a PR.

## PHASE 15 - Clean up to avoid charges
```powershell
az group delete -n rg-euc-ops --yes --no-wait
```
Do this after taking screenshots. (Redeploy any time by running the workflow.)

---
## Rollback (a JD item)
Actions > Deploy > Run workflow > set **ref** to an older tag or commit SHA. Tag releases with `git tag v1.0.0; git push --tags`.

## 3-day schedule
- **Day 1:** Phases 0-7 (everything working end to end).
- **Day 2:** Phases 8, 10, 11, 12.
- **Day 3:** Phases 9/13 (optional), 14, then practice explaining the architecture diagram in the README out loud (2 minutes).
