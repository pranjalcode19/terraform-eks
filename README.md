# Terraform EKS — AI Platform Infrastructure

Production-grade EKS cluster provisioned with Terraform. Designed to run the full AI platform (langchain-agent, langgraph-multiagent, vllm-inference, openwebui, langfuse, ArgoCD).

## Architecture

```
VPC (10.0.0.0/16)
├── Public Subnets  (10.0.101.0/24, 10.0.102.0/24)  → Load balancers only
│   └── NAT Gateway (one per AZ for HA)
└── Private Subnets (10.0.1.0/24, 10.0.2.0/24)     → All worker nodes
    └── EKS Worker Nodes
        ├── system group    (t3.medium, on-demand)   → ArgoCD, Prometheus, CoreDNS
        ├── ai-workloads    (t3.large, SPOT)          → AI services
        └── gpu group       (g4dn.xlarge, optional)  → vLLM inference
```

## Key Design Decisions

**Private subnets for worker nodes**
Nodes have no public IPs — they reach the internet via NAT Gateway. Attack surface reduced: no direct inbound from internet to worker nodes.

**NAT Gateway per AZ**
One NAT per AZ instead of sharing one. Cost: ~$32/month extra. Benefit: if one AZ goes down, other AZ nodes still have internet access. Required for production HA.

**Spot instances for AI workloads**
AI services (LangChain, LangGraph, RAG) can tolerate interruption — they're stateless. Spot saves 60-80% on compute. System workloads (ArgoCD, Prometheus) stay on on-demand.

**GPU node group disabled by default**
`enable_gpu_nodes = false` — GPU instances ($0.50-3/hr) are expensive. Enable only when deploying vLLM. KEDA scales GPU nodes to 0 when idle.

**OIDC provider for IRSA**
Pods get AWS permissions via IAM role, not node-level instance profile. More secure — each pod only gets the permissions it needs, not everything the node has.

**EBS CSI driver add-on**
Required for PersistentVolumeClaims on EKS. Without it, your PVCs stay in Pending state forever.

## Usage

```bash
# 1. Configure AWS credentials
aws configure

# 2. Copy and fill in variables
cp terraform.tfvars.example terraform.tfvars

# 3. Init + plan
terraform init
terraform plan

# 4. Apply (~15 minutes — EKS cluster takes time)
terraform apply

# 5. Configure kubectl
aws eks update-kubeconfig --region ap-south-1 --name ai-platform
kubectl get nodes

# 6. Deploy AI platform via ArgoCD
kubectl create namespace argocd
kubectl apply -n argocd -f https://raw.githubusercontent.com/argoproj/argo-cd/stable/manifests/install.yaml
kubectl apply -f https://raw.githubusercontent.com/pranjalcode19/argocd-gitops/main/apps/app-of-apps.yaml
```

## Enable GPU Nodes (for vLLM)

```hcl
# terraform.tfvars
enable_gpu_nodes       = true
gpu_node_instance_type = "g4dn.xlarge"
```

```bash
terraform apply

# Install NVIDIA device plugin
kubectl apply -f https://raw.githubusercontent.com/NVIDIA/k8s-device-plugin/main/deployments/static/nvidia-device-plugin.yml
```

## Cost Estimate (ap-south-1)

| Resource | Type | Est. Cost/month |
|---|---|---|
| EKS Control Plane | Managed | ~$73 |
| System nodes (2x t3.medium) | On-demand | ~$30 |
| AI nodes (2x t3.large spot) | Spot | ~$20 |
| NAT Gateway (2x) | - | ~$65 |
| **Total (no GPU)** | | **~$188/month** |
| GPU node (g4dn.xlarge) | On-demand | +$110/month |

## Terraform State

For teams, use S3 remote backend (commented out in `versions.tf`):
```bash
# Create state bucket first
aws s3api create-bucket --bucket my-terraform-state --region ap-south-1
aws dynamodb create-table --table-name terraform-state-lock \
  --attribute-definitions AttributeName=LockID,AttributeType=S \
  --key-schema AttributeName=LockID,KeyType=HASH \
  --billing-mode PAY_PER_REQUEST
```

Then uncomment the `backend "s3"` block in `versions.tf`.

## Destroy

```bash
terraform destroy
```

Note: delete PVCs and Load Balancers before destroying — Terraform can't delete AWS resources created by Kubernetes.
