variable "region" {
  description = "AWS region"
  type        = string
  default     = "ap-south-1"   # Mumbai — closest to Pune
}

variable "environment" {
  description = "Environment name (dev/staging/prod)"
  type        = string
  default     = "dev"
}

variable "cluster_name" {
  description = "EKS cluster name"
  type        = string
  default     = "ai-platform"
}

variable "kubernetes_version" {
  description = "Kubernetes version"
  type        = string
  default     = "1.30"
}

# ── VPC ──────────────────────────────────────────────────────────────────────
variable "vpc_cidr" {
  description = "CIDR block for the VPC"
  type        = string
  default     = "10.0.0.0/16"
}

variable "availability_zones" {
  description = "AZs to deploy into (at least 2 for HA)"
  type        = list(string)
  default     = ["ap-south-1a", "ap-south-1b"]
}

variable "private_subnet_cidrs" {
  description = "Private subnets for worker nodes (not internet-facing)"
  type        = list(string)
  default     = ["10.0.1.0/24", "10.0.2.0/24"]
}

variable "public_subnet_cidrs" {
  description = "Public subnets for load balancers only"
  type        = list(string)
  default     = ["10.0.101.0/24", "10.0.102.0/24"]
}

# ── Node Groups ───────────────────────────────────────────────────────────────
variable "system_node_instance_type" {
  description = "Instance type for system node group (CoreDNS, ArgoCD, monitoring)"
  type        = string
  default     = "t3.medium"
}

variable "system_node_min" {
  type    = number
  default = 1
}

variable "system_node_max" {
  type    = number
  default = 3
}

variable "system_node_desired" {
  type    = number
  default = 2
}

variable "ai_node_instance_types" {
  description = "Instance types for AI workload spot node group"
  type        = list(string)
  default     = ["t3.large", "t3.xlarge", "t3a.large"]  # multiple types = better spot availability
}

variable "ai_node_min" {
  type    = number
  default = 1
}

variable "ai_node_max" {
  type    = number
  default = 5
}

variable "ai_node_desired" {
  type    = number
  default = 2
}

# ── GPU Node Group (optional — for vLLM) ─────────────────────────────────────
variable "enable_gpu_nodes" {
  description = "Enable GPU node group for vLLM inference"
  type        = bool
  default     = false    # set true when GPU workloads are needed
}

variable "gpu_node_instance_type" {
  description = "GPU instance type (g4dn = T4, p3 = V100)"
  type        = string
  default     = "g4dn.xlarge"   # 1x T4 16GB — cheapest GPU option
}
