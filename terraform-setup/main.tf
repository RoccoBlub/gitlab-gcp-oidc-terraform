# main.tf

terraform {
  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 7.7.0"
    }
  }
}

provider "google" {
  project = var.project_id
}

# Get project details, including the project number
data "google_project" "project" {
  project_id = var.project_id
}

# Step 1: Enable required Google APIs
resource "google_project_service" "apis" {
  for_each           = toset(var.apis_to_enable)
  project            = var.project_id
  service            = each.key
  disable_on_destroy = false
}

# Step 2: Create a Service Account (SA) for CI
resource "google_service_account" "gitlab_ci" {
  project      = var.project_id
  account_id   = var.sa_name
  display_name = "GitLab CI Service Account"
  
  # Wait for APIs to be enabled before creating
  depends_on = [google_project_service.apis]
}

# Step 2: Grant least-privilege roles your CI needs
resource "google_project_iam_member" "gitlab_ci_roles" {
  for_each = toset(var.ci_roles)
  project  = var.project_id
  role     = each.key
  member   = "serviceAccount:${google_service_account.gitlab_ci.email}"
}

# Step 3: Create Workload Identity Pool
resource "google_iam_workload_identity_pool" "gitlab" {
  project    = var.project_id
  workload_identity_pool_id = var.pool_id
  display_name              = "GitLab CI Pool"

  # Wait for APIs to be enabled
  depends_on = [google_project_service.apis]
}

# Step 3: Create Workload Identity Provider for GitLab
resource "google_iam_workload_identity_pool_provider" "gitlab" {
  project                             = var.project_id
  workload_identity_pool_id           = google_iam_workload_identity_pool.gitlab.workload_identity_pool_id
  workload_identity_pool_provider_id  = var.provider_id
  display_name                        = "GitLab OIDC"

  oidc {
    issuer_uri = var.gitlab_issuer_uri
  }

  # This mapping is taken directly from Step 3 of your guide
  attribute_mapping = {
    "google.subject"           = "assertion.sub"
    "attribute.aud"            = "assertion.aud"
    "attribute.sub"            = "assertion.sub"
    "attribute.project_path"   = "assertion.project_path"
    "attribute.namespace_path" = "assertion.namespace_path"
    "attribute.ref"            = "assertion.ref"
    "attribute.ref_type"       = "assertion.ref_type"
    "attribute.repository"     = "assertion.project_path"
  }
}

# Step 4: Allow the GitLab identities to impersonate the Service Account
# This binds the SA's 'workloadIdentityUser' role to identities 
# from the pool that match the 'attribute.repository'.
resource "google_service_account_iam_member" "gitlab_ci_wif_user" {
  service_account_id = google_service_account.gitlab_ci.name
  role                 = "roles/iam.workloadIdentityUser"
  
  # This 'principalSet' format allows any branch/ref from the specified repository
  member = "principalSet://iam.googleapis.com/projects/${data.google_project.project.number}/locations/global/workloadIdentityPools/${google_iam_workload_identity_pool.gitlab.workload_identity_pool_id}/attribute.repository/${var.gitlab_project_path}"
}

/*
# --- Optional: Restrict to a specific branch (e.g., 'main') ---
# If you want to lock this down further, comment out the resource above 
# and uncomment this one. This adds a condition, just like in Step 4.

resource "google_service_account_iam_member" "gitlab_ci_wif_user_main_branch" {
  service_account_id = google_service_account.gitlab_ci.name
  role                 = "roles/iam.workloadIdentityUser"
  member               = "principalSet://iam.googleapis.com/projects/${data.google_project.project.number}/locations/global/workloadIdentityPools/${google_iam_workload_identity_pool.gitlab.workload_identity_pool_id}/attribute.repository/${var.gitlab_project_path}"

  condition {
    title       = "gitlab-main"
    description = "Only main branch"
    expression  = "attribute.ref == \"refs/heads/main\""
  }
}
*/