\# Self-Healing AWS Landing Zone



A secure AWS environment built with Terraform. It scans infrastructure code for security problems and automatically restores S3 public access protection if someone removes it.



\## The problem



One wrong setting on a storage bucket can expose private data to the internet. Finding and fixing these mistakes by hand is slow, so this project does it automatically.



\## How the auto-fix works



```mermaid

flowchart LR

&#x20;   A\[Someone removes bucket protection] --> B\[CloudTrail records the change]

&#x20;   B --> C\[EventBridge detects it]

&#x20;   C --> D\[Lambda restores the protection]

```



\## Features



\- \*\*Infrastructure as code:\*\* the environment can be deleted and rebuilt from Terraform

\- \*\*Private network:\*\* a VPC with two private subnets and no internet gateway

\- \*\*Network security:\*\* the default security group blocks all traffic, and VPC Flow Logs record network activity

\- \*\*Automated checks:\*\* GitHub Actions runs formatting, validation and Checkov security scans on every pull request

\- \*\*Automatic remediation:\*\* CloudTrail, EventBridge and a Python Lambda function restore S3 Block Public Access

\- \*\*Least privilege:\*\* the Lambda function can only change this project's buckets and write to its own log

- **Self-service networks:** teams request a private network by adding themselves to `teams.yaml` in a pull request

- **Automated deployment:** GitHub Actions previews changes on pull requests and builds them after merging

- **No stored AWS keys:** GitHub signs in with OIDC, using a read-only role for previews and a deploy role that only the `main` branch can use

- **Shared state:** Terraform state is kept in S3, with versioning and locking


\## Files



| File | Purpose |

|---|---|

| `main.tf` | VPC and private subnets |

| `security.tf` | Default security group and flow logs |

| `autofix.tf` | CloudTrail, EventBridge, Lambda and S3 |

| `remediate.py` | Python code that restores bucket protection |

| `.github/workflows/checks.yml` | Automated code and security checks |

| `.checkov.yaml` | Checks skipped for this demo, with notes |

| `teams.yaml` | List of teams and their network ranges |

| `teams.tf` | Builds a network for each team |

| `github.tf` | Roles that let GitHub sign in to AWS |

| `backend.tf` | Stores Terraform state in S3 |



## Request a team network

Add the team to `teams.yaml`, using a range that isn't already taken:

```yaml
  marketing:
    cidr: 10.30.0.0/16
```

Open a pull request. GitHub checks the code and previews the changes. After the pull request is merged, GitHub builds the network.


\## Design decisions



\- \*\*Event-driven rather than scheduled:\*\* the fix runs when a change happens, instead of waiting for the next scan.

\- \*\*Avoiding an endless loop:\*\* the fix triggers its own event, so the function checks the bucket first and stops if it's already protected.

\- \*\*Keeping costs low:\*\* there is no NAT gateway or paid encryption key, and Lambda only runs when needed.



\## Next steps



\- Separate AWS accounts for each team


\- Slack alerts when a problem is fixed


## Related project

[AWS FinOps Engine](https://github.com/Yash-Bhundia/aws-finops-engine) runs on this landing zone. It reuses the GitHub OIDC roles and state bucket, reports costs per team using the `Team` tags, finds waste, switches off idle servers and blocks over-budget changes.
