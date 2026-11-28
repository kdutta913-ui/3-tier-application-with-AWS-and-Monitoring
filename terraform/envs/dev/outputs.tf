output "cluster_name" {
  value = module.eks.cluster_name
}

output "ecr_repository_urls" {
  value = { for k, r in aws_ecr_repository.ems : k => r.repository_url }
}

output "github_ci_role_arn" {
  description = "Put this ARN in the GitHub Actions workflow (role-to-assume)"
  value       = aws_iam_role.github_ci.arn
}

output "kubeconfig_command" {
  value = "aws eks update-kubeconfig --region ${var.region} --name ${module.eks.cluster_name}"
}
