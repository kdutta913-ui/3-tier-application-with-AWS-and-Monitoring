module "eks" {
  source  = "terraform-aws-modules/eks/aws"
  version = "~> 20.0"

  cluster_name    = var.cluster_name
  cluster_version = var.kubernetes_version

  vpc_id     = module.vpc.vpc_id
  subnet_ids = module.vpc.private_subnets # nodes live in PRIVATE subnets

  # Lets you run kubectl from your laptop. Production: restrict this to your
  # office/VPN CIDR, or make the endpoint private only.
  cluster_endpoint_public_access = true

  # The IAM identity that creates the cluster becomes a cluster admin.
  enable_cluster_creator_admin_permissions = true

  # EBS CSI driver: lets Kubernetes create AWS disks for PVCs (Mongo needs one).
  cluster_addons = {
    aws-ebs-csi-driver = {
      most_recent = true
    }
  }

  # Managed node group: AWS handles node provisioning and upgrades.
  eks_managed_node_groups = {
    default = {
      instance_types = [var.node_instance_type]
      min_size       = 2
      max_size       = 4
      desired_size   = 2

      # Simple for a short test: give the node role the EBS driver policy.
      # Production: use IRSA / Pod Identity so only the driver Pod gets it.
      iam_role_additional_policies = {
        ebs_csi = "arn:aws:iam::aws:policy/service-role/AmazonEBSCSIDriverPolicy"
      }
    }
  }
}
