# Deploying TrialSentinel to AWS

One EC2 instance runs the production compose stack (API, PostgreSQL, Qdrant, Redis). It has
**no inbound ports**: you reach the API through an AWS Systems Manager port-forwarding
tunnel. Deploy for a demo, then tear down; the app stack costs nothing while destroyed.
Design and trade-offs: `docs/adr/0007-aws-single-instance-deployment.md`.

## Costs (us-east-1, while running)

| Item | Approximate cost |
|---|---|
| t3.large instance | about $0.08/hour |
| 30 GB gp3 volume, public IPv4 address | a few cents/day |
| ECR image (~1.5 GB) and S3 bundle | cents/month, deleted at teardown |
| Bedrock tokens | a fraction of a cent per audit |

Check current prices in the AWS pricing pages before relying on these figures.

## One-time setup

1. **Deployer role** (in the AWS console, signed in with an administrator):
   - IAM → Policies → Create policy → JSON: paste `infra/iam/deployer-policy.json`;
     name it `trialsentinel-deployer`.
   - IAM → Roles → Create role → Custom trust policy: paste `infra/iam/deployer-trust.json`
     with `ACCOUNT_ID` replaced; attach `trialsentinel-deployer`; name the role
     `trialsentinel-deployer`.
   - IAM → Users → `medical-rag-dev` → Add permissions → Create inline policy: paste
     `infra/iam/allow-assume.json` with `ACCOUNT_ID` replaced; name it
     `trialsentinel-assume-deployer`.
2. **CLI profile** that assumes the role (no new access keys):
   ```powershell
   aws configure set role_arn arn:aws:iam::<ACCOUNT_ID>:role/trialsentinel-deployer --profile trialsentinel
   aws configure set source_profile default --profile trialsentinel
   aws configure set region us-east-1 --profile trialsentinel
   aws sts get-caller-identity --profile trialsentinel   # Arn should end in trialsentinel-deployer/...
   ```
3. **Session Manager plugin** for the tunnel: install from the AWS documentation page
   "Install the Session Manager plugin for the AWS CLI" (Windows installer), then check
   `session-manager-plugin --version`.
4. **Budget alarm** (kept when the app is torn down):
   ```powershell
   $env:AWS_PROFILE = "trialsentinel"
   terraform -chdir=infra/guardrails init
   terraform -chdir=infra/guardrails apply -var "alert_email=<your email>"
   ```
   Confirm the subscription email AWS sends.
5. **Secrets** in SSM Parameter Store (never in Terraform or git):
   `.\scripts\aws\put-secrets.ps1` (the new API key goes to your clipboard only).

## Deploy, use, tear down

Run these scripts in **Windows PowerShell or Windows Terminal, not PowerShell ISE**: ISE cannot
pass keyboard input to Terraform, so its "Enter a value: yes" prompts cannot be answered there.
If a prompt cannot be answered, use `.\scripts\aws\teardown.ps1 -AutoApprove`.

```powershell
docker compose up -d                 # dev stack with your data
.\scripts\export-data.ps1            # writes .\restore with checksums
.\scripts\aws\deploy.ps1             # two terraform approvals; prints the tunnel command
```

The instance takes 5-10 minutes to install Docker, pull the image and restore the data.
Then, in a separate window, open the tunnel and leave it running:

```powershell
$env:AWS_PROFILE = "trialsentinel"
aws ssm start-session --region us-east-1 --target <instance id> --document-name AWS-StartPortForwardingSession --parameters portNumber=8000,localPortNumber=8000
```

and use `http://127.0.0.1:8000/readyz` and `/docs` as locally.

**Always tear down after a demo:**

```powershell
.\scripts\aws\teardown.ps1           # destroy, then check nothing is left (-AutoApprove: no prompt)
```

## LLM provider

The instance uses Amazon Bedrock with its own role (no keys). Until Bedrock inference is
enabled for the account, the stack, data, `/readyz` and the tunnel all work, and audits fail
with a clear Bedrock error; no redeploy is needed once AWS enables it.
