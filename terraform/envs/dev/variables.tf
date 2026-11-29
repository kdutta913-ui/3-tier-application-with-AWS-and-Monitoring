variable "region" {
  type    = string
  default = "ap-south-1"
}

variable "environment" {
  type    = string
  default = "dev"
}

variable "cluster_name" {
  type    = string
  default = "ems-dev"
}

variable "kubernetes_version" {
  description = "EKS version. No default on purpose: pick a CURRENT standard-support version (see README steps)"
  type        = string
}

variable "node_instance_type" {
  type    = string
  default = "m7i-flex.large" # 2 vCPU / 8 GiB. Check it is offered in your region.
}

variable "vpc_cidr" {
  type    = string
  default = "10.0.0.0/16"
}

variable "github_repo" {
  description = "owner/repo allowed to push images via OIDC"
  type        = string
  default     = "kdutta913-ui/3-tier-application-with-AWS-and-Monitoring"
}
