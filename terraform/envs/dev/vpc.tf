data "aws_availability_zones" "available" {
  state = "available"
}

locals {
  # Two AZs: if one datacenter fails, the app keeps running in the other.
  azs = slice(data.aws_availability_zones.available.names, 0, 2)
}

module "vpc" {
  source  = "terraform-aws-modules/vpc/aws"
  version = "~> 5.0"

  name = "${var.cluster_name}-vpc"
  cidr = var.vpc_cidr
  azs  = local.azs

  # Private: worker nodes (no inbound from internet).
  private_subnets = [for i, az in local.azs : cidrsubnet(var.vpc_cidr, 4, i)]
  # Public: load balancers and NAT gateway.
  public_subnets = [for i, az in local.azs : cidrsubnet(var.vpc_cidr, 8, 48 + i)]

  # NAT gives private nodes OUTBOUND-only internet (pull images, updates).
  enable_nat_gateway = true
  # One shared NAT = cheaper (dev). Production: one per AZ (single_nat_gateway = false).
  single_nat_gateway = true

  enable_dns_hostnames = true

  # Tags the AWS load balancer controller uses to pick subnets.
  # Two tags are needed: the role tag (public vs internal) AND the cluster tag
  # (which cluster owns this subnet). Without the cluster tag the load balancer
  # integration says "could not find any suitable subnets" and the Service
  # stays <pending> forever.
  public_subnet_tags = {
    "kubernetes.io/role/elb"                    = 1
    "kubernetes.io/cluster/${var.cluster_name}" = "shared"
  }
  private_subnet_tags = {
    "kubernetes.io/role/internal-elb"           = 1
    "kubernetes.io/cluster/${var.cluster_name}" = "shared"
  }
}
