output "gcp_project_id" {
  value       = var.project_id
  description = "Value for GitLab CI/CD variable 'PROJECT_ID'."
}

output "gcp_project_number" {
  value       = data.google_project.project.number
  description = "Value for GitLab CI/CD variable 'PROJECT_NUMBER'."
}

output "gcp_service_account_email" {
  value       = google_service_account.gitlab_ci.email
  description = "Value for GitLab CI/CD variable 'SERVICE_ACCOUNT'."
}

output "gcp_provider_id_full" {
  value       = google_iam_workload_identity_pool_provider.gitlab.name
  description = "Value for GitLab CI/CD variable 'PROVIDER_ID'. This is the full resource name."
}