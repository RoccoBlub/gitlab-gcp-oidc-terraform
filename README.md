# Google Cloud OIDC for GitLab CI/CD (Terraform setup)

This project provisions everything you need to authenticate GitLab CI/CD jobs to Google Cloud using OpenID Connect (OIDC) with Workload Identity Federation (WIF). It creates a service account with least‑privilege roles, a Workload Identity Pool + Provider for GitLab, and the IAM binding that lets GitLab OIDC identities impersonate the service account.

## What this sets up
- Enables required Google Cloud APIs.
- Creates a dedicated CI Service Account (SA) with roles you specify.
- Creates a Workload Identity Pool and an OIDC Provider for GitLab.
- Grants the `roles/iam.workloadIdentityUser` binding to GitLab identities for your repository, allowing token exchange for the SA.

## Author
- Rocco (GitHub: @RoccoBlub)

## Prerequisites
- Terraform installed.
- Google Cloud project and permission to:
  - Enable services, create IAM Service Accounts, and update IAM policies.
- GitLab project where pipelines will run with OIDC `id_tokens`.
- Locally authenticated to Google Cloud (e.g., `gcloud auth application-default login` or `gcloud auth login`) for Terraform to apply changes.

## Repository layout
- `terraform-setup/`
  - `main.tf` — resources (APIs, Service Account, WIF Pool & Provider, IAM binding)
  - `variables.tf` — configurable variables with sensible defaults
  - `outputs.tf` — values to copy into GitLab CI/CD variables
  - `terraform.tfvars.example` — fill in and copy to `terraform.tfvars`
- `.gitlab-ci.yml` — example job template to use the OIDC token and authenticate to GCP

## Configuration

1) Copy and edit Terraform variables

```sh
cd terraform-setup
cp terraform.tfvars.example terraform.tfvars
```

Open `terraform.tfvars` and set:

- `project_id` — your GCP project ID (e.g. `my-gcp-project`).
- `gitlab_project_path` — your GitLab project path in `group/project` format (e.g. `mygroup/myrepo`).
- Optional:
  - `gitlab_issuer_uri` — OIDC issuer for GitLab. Defaults to `https://gitlab.com`. For self‑managed GitLab, set your instance URL.
  - `ci_roles` — list of IAM roles to grant the CI Service Account. Start least‑privileged and add only what you need.

2) Initialize and apply

```sh
terraform init
terraform plan
terraform apply
```

3) Copy outputs into GitLab CI/CD variables

After apply, Terraform prints these outputs:

- `gcp_project_id` → set GitLab variable `PROJECT_ID`
- `gcp_project_number` → set GitLab variable `PROJECT_NUMBER` (or your preferred name)
- `gcp_service_account_email` → set GitLab variable `SERVICE_ACCOUNT`
- `gcp_provider_id_full` → set GitLab variable `PROVIDER_ID` (this is the full provider resource name)

In GitLab: Settings → CI/CD → Variables
- Create the variables above.
- Mark them as “protected” if you only want protected branches/tags to use them.

## Using in GitLab CI/CD

Here is a minimal pipeline job that:
- Requests an OIDC token with the correct audience for your WIF provider
- Exchanges it via `gcloud ... create-cred-config`
- Logs in and sets the active project

```yaml
stages:
  - test

.gcp_oidc_auth:
  image: google/cloud-sdk:slim
  id_tokens:
    GCP_OIDC_TOKEN:
      aud: "//iam.googleapis.com/${PROVIDER_ID}"
  tags:
    - your-runner-tag
  script:
    - TOKEN_FILE="$(pwd)/.gcp_oidc_token"
    - CREDS_FILE="$(pwd)/.gcp_creds.json"
    - echo "${GCP_OIDC_TOKEN}" > "${TOKEN_FILE}"
    - gcloud iam workload-identity-pools create-cred-config "${PROVIDER_ID}" \
        --service-account="${SERVICE_ACCOUNT}" \
        --output-file="${CREDS_FILE}" \
        --credential-source-file="${TOKEN_FILE}"
    - export GOOGLE_APPLICATION_CREDENTIALS="${CREDS_FILE}"
    - gcloud auth login --cred-file="${CREDS_FILE}"
    - gcloud config set project "${PROJECT_ID}"

# Example job that just verifies auth
verify_gcp_oidc:
  stage: test
  needs: []
  tags:
    - your-runner-tag
  extends: [ .gcp_oidc_auth ]
  script:
    - echo "Active accounts:" && gcloud auth list
    - echo "Project:" && gcloud config get-value project
    - gcloud projects get-iam-policy "${PROJECT_ID}" --format=json | head -n 20
```

Notes:
- `aud` must match the full provider resource name, prefixed with `//iam.googleapis.com/`.
- Ensure your runner tag(s) match your own environment.

## Optional security hardening
- Restrict access to a branch (e.g., only `main`). Swap the broad IAM member binding with the conditional one in `main.tf`:

```hcl
resource "google_service_account_iam_member" "gitlab_ci_wif_user_main_branch" {
  service_account_id = google_service_account.gitlab_ci.name
  role               = "roles/iam.workloadIdentityUser"
  member             = "principalSet://iam.googleapis.com/projects/${data.google_project.project.number}/locations/global/workloadIdentityPools/${google_iam_workload_identity_pool.gitlab.workload_identity_pool_id}/attribute.repository/${var.gitlab_project_path}"

  condition {
    title       = "gitlab-main"
    description = "Only main branch"
    expression  = "attribute.ref == \"refs/heads/main\""
  }
}
```

- Use the least‑privilege set of roles in `ci_roles`.
- Consider a dedicated SA per repository or per environment.

## Troubleshooting
- 403 "principal not in set" or similar:
  - Confirm `gitlab_project_path` matches exactly the `group/project` path in GitLab.
  - Ensure your GitLab job requests an id_token and the `aud` uses the full provider ID.
- Invalid audience (`aud`) or cannot exchange token:
  - `PROVIDER_ID` must be the full resource name, like `projects/<NUMBER>/locations/global/workloadIdentityPools/<POOL>/providers/<PROVIDER>` and the `aud` must be `//iam.googleapis.com/${PROVIDER_ID}`.
- Roles/permissions issues:
  - Add the minimal additional roles into `ci_roles` and re‑apply.
- Newly created provider/policy may take a minute to propagate. Retry.

## Clean up
To remove all resources created by this setup:

```sh
terraform destroy
```

APIs are left enabled by design (`disable_on_destroy = false`) to avoid disrupting other workloads.

## References
- GitLab → Google Cloud with OIDC: https://docs.gitlab.com/ee/ci/cloud_services/google_cloud/
