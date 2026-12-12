# Self-Healing AWS Landing Zone

A secure, self-service AWS environment built with Terraform. Teams request their own private network through a pull request, every change is scanned and previewed before it's deployed, and security mistakes are fixed automatically.

## The problem

Teams need cloud environments quickly, but setting them up by hand is slow and error-prone. One wrong setting, such as a storage bucket opened to the internet, can expose private data. This project makes the secure setup the default and fixes mistakes as they happen.

## What it does

| Feature | How it works |
|---|---|
| **Self-service networks** | A team adds itself to `teams.yaml` in a pull request. Once merged, GitHub builds its private network automatically |
| **Secure by default** | Every network has private subnets only, a default security group that blocks all traffic, and VPC Flow Logs |
| **Automatic remediation** | If someone removes an S3 bucket's public access protection, CloudTrail and EventBridge trigger a Lambda that restores it within seconds |
| **Checks on every change** | GitHub Actions runs formatting, validation and Checkov security scans, then previews the changes in AWS |
| **Deploy on merge** | Merging to `main` deploys the changes. Nothing is applied by hand |
| **No stored AWS keys** | GitHub signs in with OIDC: a read-only role for previews, and a deploy role that only `main` can use |
| **Protected `main` branch** | Changes need a pull request with passing checks and a successful plan |

## How a change is deployed

```mermaid
flowchart LR
    A[Pull request] --> B[Checks: format, validate, Checkov]
    A --> C[Plan with read-only role]
    B --> D{All passed?}
    C --> D
    D -- yes --> E[Merge to main]
    E --> F[Apply with deploy role]
```

## How the auto-fix works

```mermaid
flowchart LR
    A[Someone removes bucket protection] --> B[CloudTrail records the change]
    B --> C[EventBridge detects it]
    C --> D[Lambda restores the protection]
```

## Request a team network

Add the team to `teams.yaml`, using a `/16` range that isn't already taken:

```yaml
teams:
  payments:
    cidr: 10.10.0.0/16
  analytics:
    cidr: 10.20.0.0/16
  marketing:
    cidr: 10.30.0.0/16
```

Open a pull request. GitHub checks the code and previews the changes. After the pull request is merged, GitHub builds the network, with two subnets, a locked-down security group and flow logs. An invalid range is rejected before anything is built.

## Results

- **Security scan:** on the first pull request, Checkov found an open default security group and missing flow logs. Both were fixed before merging.
- **Auto-fix:** when bucket protection was removed on purpose, the Lambda restored it about a second after it was triggered.
- **Self-service:** the `marketing` network was requested by editing one file, and built automatically after merging.

## Files

| File | Purpose |
|---|---|
| `main.tf` | Provider, default `Team` tags, and the main VPC and subnets |
| `security.tf` | Default security group and flow logs |
| `teams.yaml` | Teams and their network ranges |
| `teams.tf` | Builds a network for each team |
| `autofix.tf`, `remediate.py` | CloudTrail, EventBridge and the Lambda that restores bucket protection |
| `github.tf` | OIDC provider and the roles GitHub uses to sign in |
| `backend.tf` | Stores Terraform state in S3, with versioning and locking |
| `.github/workflows/checks.yml` | Checks, plan and deploy |
| `.checkov.yaml` | Security checks skipped for this project, with reasons |

## Design decisions

- **Event-driven rather than scheduled:** the fix runs when a change happens, instead of waiting for the next scan.
- **Avoiding an endless loop:** the fix triggers its own event, so the function checks the bucket first and stops if it's already protected.
- **Two roles for GitHub:** previews use a read-only role, so a pull request can never change AWS. Only `main` can use the deploy role.
- **Keeping costs low:** there's no NAT gateway, firewall or paid encryption key, and Lambda only runs when needed.
- **Working within account limits:** this AWS account can't use AWS Organizations or other regions, so teams get separate networks in one account rather than separate accounts.

## Next steps

- Separate AWS accounts for each team, using AWS Organizations
- Shared networking with Transit Gateway and AWS Network Firewall
- Slack alerts when a problem is fixed

## Related project

[AWS FinOps Engine](https://github.com/Yash-Bhundia/aws-finops-engine) runs on this landing zone. It reuses the GitHub OIDC roles and state bucket, reports costs per team using the `Team` tags, finds waste, switches off idle servers and blocks over-budget changes.
