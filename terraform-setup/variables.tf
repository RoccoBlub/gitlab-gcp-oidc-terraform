variable "project_id" {
  type        = string
  description = "The GCP Project ID"
}

variable "gitlab_project_path" {
  type        = string
  description = "The GitLab project path in 'group/project' format."
}

variable "gitlab_issuer_uri" {
  type        = string
  description = "The OIDC issuer URI for your GitLab instance."
  default     = "https://gitlab.com"
}

variable "sa_name" {
  type        = string
  description = "The short name for the Service Account to create."
  default     = "gitlab-ci-sa"
}

variable "pool_id" {
  type        = string
  description = "The ID for the Workload Identity Pool."
  default     = "gitlab-ci-pool"
}

variable "provider_id" {
  type        = string
  description = "The ID for the Workload Identity Pool Provider."
  default     = "gitlab-oidc"
}

variable "ci_roles" {
  type        = list(string)
  description = "List of roles to grant to the CI Service Account."
  # Start with least-privilege examples from your doc.
  # Add any other roles your CI job needs from Step 2/8.
  default = [
    "roles/artifactregistry.writer",
    "roles/run.admin",
    "roles/secretmanager.secretAccessor"
  ]
}

variable "apis_to_enable" {
  type        = list(string)
  description = "A list of Google APIs to enable for the project."
  default = [
    "iam.googleapis.com",
    "iamcredentials.googleapis.com",
    "artifactregistry.googleapis.com",
    "run.googleapis.com",
    "secretmanager.googleapis.com",
    "cloudbuild.googleapis.com",
    "cloudresourcemanager.googleapis.com"
  ]
}