module "eks" {
  source  = "terraform-aws-modules/eks/aws"
  version = "~> 20.0"

  cluster_name    = var.cluster_name
  cluster_version = "1.33"

  vpc_id     = module.vpc.vpc_id
  subnet_ids = module.vpc.private_subnets # nodes live in PRIVATE subnets

  # Lets you run kubectl from your laptop. Production: restrict this to your
  # office/VPN CIDR, or make the endpoint private only.
  cluster_endpoint_public_access = true

  # The IAM identity that creates the cluster becomes a cluster admin.
  enable_cluster_creator_admin_permissions = true

  # Managed node group: AWS handles node provisioning and upgrades.
  eks_managed_node_groups = {
    default = {
      instance_types = ["t3.medium"] # 2 vCPU / 4 GiB: fits our small app
      min_size       = 2
      max_size       = 4
      desired_size   = 2
    }
  }
}
