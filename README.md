
# Terraform + AI AIOps Pipeline

An automated pipeline that **reviews Terraform changes before they reach AWS**.
When someone opens a Pull Request, the pipeline checks the code, scans for security problems, estimates cost, and asks a local AI model (Ollama) to explain the risks in simple words. The report goes to the Pull Request and to Slack. Production is only changed after a human approves.

> **Rule of this project:** AI explains the risk. Security tools enforce the risk. Humans approve production. Terraform applies only after approval.

![Architecture](architecture.png)

## What it does

| Step | What happens |
| --- | --- |
| 1 | A developer writes Terraform code and opens a Pull Request |
| 2 | GitHub Actions starts a job on a **self-hosted runner** (an EC2 server) |
| 3 | `terraform fmt`, `validate` and `plan` run against the S3 remote backend |
| 4 | **TFLint** checks code quality, **Checkov** checks security and compliance |
| 5 | **Infracost** estimates the cost (optional, needs an API key) |
| 6 | **Ollama** (local AI) reads the plan and tool results and writes a risk report |
| 7 | The report is posted as a **PR comment** and sent to **Slack** |
| 8 | Production apply needs **manual approval** (GitHub Environment) |
| 9 | A nightly **drift detection** job finds manual changes made outside Terraform |

## Tools used

| Tool | Purpose |
| --- | --- |
| Terraform | AWS infrastructure provisioning |
| GitHub Actions | CI/CD automation |
| Self-hosted runner (EC2) | Runs the workflows on a server that also hosts Ollama |
| AWS S3 backend | Stores remote Terraform state with versioning, encryption and locking |
| TFLint | Terraform code quality checks |
| Checkov | Security and compliance scanning |
| Infracost | Cloud cost estimation |
| Ollama (`llama3.2:3b`) | Local AI review engine, no paid API needed |
| Python | AI review and Slack scripts |
| Slack webhook | Sends reports to the DevOps team |

## Folder structure

```
terraform-ai-reviewer/
├── backend.tf              # S3 backend (settings passed at init)
├── backend-dev.hcl         # dev state location
├── backend-prod.hcl        # prod state location
├── provider.tf
├── variables.tf
├── main.tf                 # VPC, subnet, route table, security group, network interface
├── outputs.tf
├── .tflint.hcl
├── .checkov.yml
├── envs/
│   ├── dev.tfvars
│   └── prod.tfvars
├── ai/
│   ├── ai_review.py        # asks Ollama to review the plan
│   ├── slack_send.py       # sends the report to Slack
│   └── requirements.txt
└── .github/workflows/
    ├── terraform-pr-review.yml
    ├── terraform-prod-apply.yml
    ├── terraform-drift-detection.yml
    └── terraform-destroy.yml
```

## Setup guide

### 1. EC2 server (runner + AI)
- Launch **Amazon Linux 2023**, instance type **t2.xlarge** (16 GB RAM is needed for the AI model), **50 GB** volume, with an IAM role that can manage the AWS resources.
- Install the tools:

```bash
sudo dnf update -y
sudo dnf install -y git unzip python3 python3-pip yum-utils
sudo yum-config-manager --add-repo https://rpm.releases.hashicorp.com/AmazonLinux/hashicorp.repo
sudo dnf install -y terraform
curl -fsSL https://ollama.com/install.sh | sh
sudo systemctl enable --now ollama
ollama pull llama3.2:3b
```

### 2. S3 bucket for Terraform state
Create a **private** S3 bucket with **versioning** enabled, then put its name in `backend-dev.hcl` and `backend-prod.hcl`.

### 3. Self-hosted runner
In your repo go to **Settings → Actions → Runners → New self-hosted runner → Linux** and run the commands GitHub shows on the EC2 server (as `ec2-user`, not root). The token on that page is private. Never commit it.

### 4. GitHub variables and secrets
**Settings → Secrets and variables → Actions**

| Type | Name | Value |
| --- | --- | --- |
| Variable | `TF_ENV` | `prod` (or `dev`) |
| Variable | `OLLAMA_MODEL` | `llama3.2:3b` |
| Variable | `OLLAMA_BASE_URL` | `http://localhost:11434/v1` |
| Variable | `PYTHON_BIN` | `python3` |
| Secret | `SLACK_WEBHOOK_URL` | your Slack incoming webhook URL |
| Secret | `INFRACOST_API_KEY` | optional |

### 5. Production approval
**Settings → Environments → New environment → `production` → Required reviewers → add yourself.**
Also create an environment named `development` if you use the destroy workflow for dev.

### 6. Set your IP
Edit `envs/dev.tfvars` and `envs/prod.tfvars` and replace `my_ip` with your public IP, for example `"49.36.10.20/32"`.

## How to use it

1. Create a branch, change the Terraform code, push, and open a **Pull Request**.
2. Wait for the **Terraform PR AI Review** workflow. Read the AI comment on the PR and the Slack message.
3. Merge the PR when the checks pass.
4. Go to **Actions → Terraform Production Apply → Run workflow**, then approve the deployment.
5. **Drift detection** runs every day at 03:30 UTC. To test it, add a tag to the security group in the AWS Console and run the workflow by hand. You will get a Slack alert.
6. Use **Terraform Destroy** to clean up and avoid AWS charges.

## Testing locally on the runner

```bash
terraform init -backend-config=backend-dev.hcl
terraform fmt -recursive
terraform validate
terraform plan -var-file=envs/dev.tfvars -out=tfplan
terraform show -no-color tfplan > tfplan.txt
python3 ai/ai_review.py > ai-report.txt
cat ai-report.txt
```

## Security notes
- No secrets are stored in this repo. Tokens and webhooks live in GitHub Secrets.
- Terraform state is stored in a private, versioned, encrypted S3 bucket with locking.
- `my_ip` limits SSH and HTTP to one trusted IP.

## Author

**Gayatri Mohapatra** — DevOps fresher (B.Sc. Botany, DevOps training at Naresh IT, Hyderabad).

