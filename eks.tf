data "aws_eks_cluster_auth" "main" {
  name = aws_eks_cluster.main.name
}

# ── EKS Cluster ───────────────────────────────────────────────────────────────
resource "aws_eks_cluster" "main" {
  name     = var.cluster_name
  version  = var.kubernetes_version
  role_arn = aws_iam_role.cluster.arn

  vpc_config {
    subnet_ids              = aws_subnet.private[*].id   # control plane in private subnets
    endpoint_private_access = true    # nodes talk to control plane privately
    endpoint_public_access  = true    # kubectl from laptop still works
    public_access_cidrs     = ["0.0.0.0/0"]  # restrict to your IP in production
  }

  # Enable control plane logging — audit trail for security/compliance
  enabled_cluster_log_types = ["api", "audit", "authenticator"]

  depends_on = [aws_iam_role_policy_attachment.cluster_policy]
}

# ── System Node Group — on-demand, always running ────────────────────────────
# Runs: CoreDNS, kube-proxy, ArgoCD, Prometheus, Grafana
resource "aws_eks_node_group" "system" {
  cluster_name    = aws_eks_cluster.main.name
  node_group_name = "${var.cluster_name}-system"
  node_role_arn   = aws_iam_role.nodes.arn
  subnet_ids      = aws_subnet.private[*].id
  instance_types  = [var.system_node_instance_type]

  scaling_config {
    min_size     = var.system_node_min
    max_size     = var.system_node_max
    desired_size = var.system_node_desired
  }

  # Label nodes so system workloads can target them
  labels = {
    role = "system"
    "node-type" = "on-demand"
  }

  update_config {
    max_unavailable = 1   # rolling update — one node at a time
  }

  depends_on = [
    aws_iam_role_policy_attachment.nodes_worker_policy,
    aws_iam_role_policy_attachment.nodes_cni_policy,
    aws_iam_role_policy_attachment.nodes_ecr_policy,
  ]
}

# ── AI Workload Node Group — spot instances, cost-optimised ──────────────────
# Runs: langchain-agent, langgraph-multiagent, devops-ai-assistant, etc.
# Multiple instance types = better spot availability + lower interruption rate
resource "aws_eks_node_group" "ai_workloads" {
  cluster_name    = aws_eks_cluster.main.name
  node_group_name = "${var.cluster_name}-ai-workloads"
  node_role_arn   = aws_iam_role.nodes.arn
  subnet_ids      = aws_subnet.private[*].id
  instance_types  = var.ai_node_instance_types

  capacity_type = "SPOT"    # 60-80% cheaper than on-demand

  scaling_config {
    min_size     = var.ai_node_min
    max_size     = var.ai_node_max
    desired_size = var.ai_node_desired
  }

  labels = {
    role = "ai-workloads"
    "node-type" = "spot"
  }

  # Taint spot nodes — only pods that tolerate spot get scheduled here
  taint {
    key    = "spot"
    value  = "true"
    effect = "NO_SCHEDULE"
  }

  update_config {
    max_unavailable = 1
  }

  depends_on = [
    aws_iam_role_policy_attachment.nodes_worker_policy,
    aws_iam_role_policy_attachment.nodes_cni_policy,
    aws_iam_role_policy_attachment.nodes_ecr_policy,
  ]
}

# ── GPU Node Group — for vLLM inference (optional) ───────────────────────────
resource "aws_eks_node_group" "gpu" {
  count = var.enable_gpu_nodes ? 1 : 0   # only created when enable_gpu_nodes=true

  cluster_name    = aws_eks_cluster.main.name
  node_group_name = "${var.cluster_name}-gpu"
  node_role_arn   = aws_iam_role.nodes.arn
  subnet_ids      = aws_subnet.private[*].id
  instance_types  = [var.gpu_node_instance_type]

  scaling_config {
    min_size     = 0    # scale to zero when no GPU workloads
    max_size     = 2
    desired_size = 1
  }

  labels = {
    role          = "gpu"
    accelerator   = "nvidia-gpu"    # used in vLLM nodeSelector
  }

  taint {
    key    = "nvidia.com/gpu"
    value  = "true"
    effect = "NO_SCHEDULE"         # only GPU-requesting pods run here
  }

  depends_on = [
    aws_iam_role_policy_attachment.nodes_worker_policy,
    aws_iam_role_policy_attachment.nodes_cni_policy,
    aws_iam_role_policy_attachment.nodes_ecr_policy,
  ]
}

# ── EKS Add-ons ───────────────────────────────────────────────────────────────
resource "aws_eks_addon" "coredns" {
  cluster_name                = aws_eks_cluster.main.name
  addon_name                  = "coredns"
  resolve_conflicts_on_update = "OVERWRITE"
}

resource "aws_eks_addon" "kube_proxy" {
  cluster_name                = aws_eks_cluster.main.name
  addon_name                  = "kube-proxy"
  resolve_conflicts_on_update = "OVERWRITE"
}

resource "aws_eks_addon" "vpc_cni" {
  cluster_name                = aws_eks_cluster.main.name
  addon_name                  = "vpc-cni"
  resolve_conflicts_on_update = "OVERWRITE"
}

resource "aws_eks_addon" "ebs_csi" {
  cluster_name                = aws_eks_cluster.main.name
  addon_name                  = "aws-ebs-csi-driver"   # required for PVC on EKS
  resolve_conflicts_on_update = "OVERWRITE"
}
