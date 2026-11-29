# AWS ↔ GitHub Actions Keyless Authentication (OIDC)

[![Terraform CI](https://github.com/Athilaf/aws-github-oidc-keyless-auth/actions/workflows/ci.yml/badge.svg)](https://github.com/Athilaf/aws-github-oidc-keyless-auth/actions/workflows/ci.yml)

Terraform module that sets up **OIDC federation** between GitHub Actions and AWS, so CI/CD
pipelines can authenticate to AWS **without storing any long-lived access key** as a repository
secret.

## The problem this solves

The common (and risky) way to let a GitHub Actions workflow talk to AWS is to create an IAM
user, generate an access key/secret pair, and paste it into the repo's secrets. That key:

- never expires on its own,
- is scoped by whatever permissions someone attached to it (which tends to grow over time),
- and if it ever leaks (a misconfigured log, a fork, a compromised dependency), it's valid from
  anywhere, indefinitely, until someone notices and rotates it.

## The approach

GitHub's OIDC provider issues a short-lived, signed identity token to every workflow run. This
module:

1. Registers GitHub's OIDC provider in AWS IAM (`aws_iam_openid_connect_provider`).
2. Creates an IAM role whose trust policy only accepts tokens whose `sub` claim matches **one
   specific repository and branch** (not "any GitHub Actions run anywhere") and whose `aud`
   claim is `sts.amazonaws.com`.
3. Attaches a narrow, least-privilege policy to that role (parameterized — see `variables.tf`).

No static credential exists anywhere. Every workflow run gets a token valid only for that run,
for that exact repo/branch, for the specific permissions granted.

### Architecture

```mermaid
flowchart LR
    A["GitHub Actions\nworkflow run"] -- "1 . requests OIDC token\n(id-token: write)" --> B["GitHub OIDC\nprovider"]
    B -- "2 . short-lived signed JWT\n(sub, aud claims)" --> A
    A -- "3 . AssumeRoleWithWebIdentity\n+ JWT" --> C["AWS STS"]
    C -- "4 . validates JWT against\ntrust policy (repo + branch)" --> D["IAM Role\n(github-actions-oidc-role)"]
    D -- "5 . temporary credentials\n(~1h, auto-expire)" --> C
    C -- "6 . returns temp credentials" --> A
    A -- "7 . calls AWS API\nwith temp credentials" --> E["AWS resource\n(e.g. Secrets Manager)"]

    style A fill:#2563eb,color:#fff
    style D fill:#16a34a,color:#fff
    style E fill:#f59e0b,color:#fff
```

### Before vs. after

```mermaid
flowchart TB
    subgraph before["Before — static IAM access key"]
        direction TB
        K["IAM user access key\nstored as GitHub secret"] --> R1["Never expires on its own"]
        K --> R2["Scope tends to grow\nover time"]
        K --> R3["Valid from anywhere\nif it ever leaks"]
    end

    subgraph after["After — OIDC federation"]
        direction TB
        O["Short-lived token\nissued per workflow run"] --> S1["Expires automatically\n(~1h)"]
        O --> S2["Scoped to one\nrepo + branch"]
        O --> S3["Nothing to leak —\nno credential at rest"]
    end

    style before fill:#fef2f2
    style after fill:#f0fdf4
```

### The handshake, step by step

```mermaid
sequenceDiagram
    participant WF as GitHub Actions workflow
    participant GH as GitHub OIDC provider
    participant STS as AWS STS
    participant IAM as IAM Role (trust policy)
    participant API as AWS API (e.g. Secrets Manager)

    WF->>GH: Request OIDC token (permissions: id-token: write)
    GH-->>WF: Signed JWT (sub: repo:org/repo:ref:refs/heads/main, aud: sts.amazonaws.com)
    WF->>STS: AssumeRoleWithWebIdentity(role_arn, JWT)
    STS->>IAM: Does JWT's sub/aud match the trust policy?
    IAM-->>STS: Match -> allow
    STS-->>WF: Temporary credentials (~1h TTL)
    WF->>API: Call with temporary credentials
    API-->>WF: Response
    Note over WF,API: No long-lived key existed at any point in this flow.
```

## Usage

```hcl
module "github_oidc" {
  source = "./terraform"

  github_org          = "your-org"
  github_repo         = "your-repo"
  github_branch       = "main"
  role_name           = "github-actions-deploy"
  allowed_secret_arns = ["arn:aws:secretsmanager:us-east-1:111122223333:secret:prod/*"]
}
```

In the GitHub Actions workflow itself:

```yaml
permissions:
  id-token: write   # required to request the OIDC token
  contents: read

jobs:
  deploy:
    runs-on: ubuntu-latest
    steps:
      - uses: aws-actions/configure-aws-credentials@v4
        with:
          role-to-assume: ${{ secrets.AWS_ROLE_ARN }}   # output of this module, not a secret key
          aws-region: us-east-1
      - run: aws secretsmanager get-secret-value --secret-id prod/example
```

No `AWS_ACCESS_KEY_ID` / `AWS_SECRET_ACCESS_KEY` anywhere in the workflow or the repo settings.

## Note on the OIDC thumbprint

AWS's `aws_iam_openid_connect_provider` resource takes a `thumbprint_list`. GitHub has rotated
its signing certificate before, which changes the correct thumbprint value over time. This
module exposes it as a variable (see `variables.tf`) with a comment pointing to where to get the
current value — **verify it against AWS/GitHub's current documentation before applying**, rather
than trusting a hardcoded value that may be stale by the time you read this.

## What's validated by CI (and what isn't)

The workflow in `.github/workflows/ci.yml` runs `terraform fmt -check`, `terraform validate`,
`tflint` and `checkov` on every push — all static analysis, none of it requires an AWS account
or credentials. That's why the badge below can be genuinely green without this repository owning
or paying for any live AWS infrastructure: this is a reference implementation, meant to be
copied into a real project's Terraform and adapted (org/repo/role name/permissions), not a
hosted service.

## License

MIT — see `LICENSE`.
