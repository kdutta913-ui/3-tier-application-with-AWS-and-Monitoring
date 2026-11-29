# EMS - 3-Tier Application on Kubernetes, AWS and GitOps

[![CI](https://github.com/kdutta913-ui/3-tier-application-with-AWS-and-Monitoring/actions/workflows/ci.yml/badge.svg)](https://github.com/kdutta913-ui/3-tier-application-with-AWS-and-Monitoring/actions/workflows/ci.yml)

A DevOps rebuild of the **Employee Management System (EMS)**: a React frontend, a Node.js/Express backend
with Socket.IO, MongoDB, and a Python/Flask service that serves 7 machine-learning models.
The application code comes from [kdutta913-ui/EMS](https://github.com/kdutta913-ui/EMS); this repository adds
everything needed to **build, secure, ship and run it in production style**: Docker, CI with vulnerability
scanning, Kubernetes, GitOps with ArgoCD, and Terraform for AWS (VPC, EKS, ECR, remote state, OIDC).

> Application features and local development notes for the app itself are in [EMS/README.md](EMS/README.md).

---

## Architecture

### Runtime

![Runtime architecture](docs/architecture.svg)

| Component | Technology | Notes |
|---|---|---|
| Ingress | ingress-nginx | One entry point. `/` goes to the frontend; `/api` and `/socket.io` go to the backend. Cookie stickiness keeps a Socket.IO client on one backend Pod |
| Frontend | React build served by `nginx-unprivileged` | 2 replicas, runs as uid 101 on port 8080. Built with the relative API URL `/api`, so the same image works on any domain |
| Backend | Node.js, Express, Socket.IO, JWT | 2 replicas, port 5000, health endpoint `/api/health` |
| AI service | Flask + gunicorn, scikit-learn 1.8.0, xgboost | 1 replica (each worker loads all 7 models), port 8001, health endpoint `/health` |
| Database | MongoDB 7 | In-cluster StatefulSet with a PVC for local and test use. **Production: MongoDB Atlas** |
| External | Google Gemini API | Called from the backend |

### Delivery pipeline

![Delivery pipeline](docs/pipeline.svg)

1. **CI** ([ci.yml](.github/workflows/ci.yml)) builds the three images in a matrix, scans each with **Trivy**
   (HIGH and CRITICAL, fixable only), and pushes to **GHCR** only if the scan passes and the branch is `main`.
   Every image is tagged with its **commit SHA**, never `latest`.
2. **GitOps:** **ArgoCD** runs inside the cluster, watches `k8s/` in this repository and keeps the cluster equal
   to Git (`prune` and `selfHeal` on). No cluster credentials are given to CI.
3. **Weekly scan** ([weekly-scan.yml](.github/workflows/weekly-scan.yml)) rebuilds every image without cache
   each Monday and rescans it, so new vulnerabilities in old images are caught.
4. **Terraform** builds the AWS side: state bucket, VPC, EKS, ECR and a GitHub OIDC role (temporary credentials,
   no stored keys).

---

## Repository layout

```text
.
├── .github/workflows/
│   ├── ci.yml                 # build, Trivy scan, push to GHCR (matrix of 3 services)
│   └── weekly-scan.yml        # Monday no-cache rebuild + rescan
├── EMS/
│   ├── backend/               # Node/Express + Socket.IO   (Dockerfile, .dockerignore)
│   ├── frontend/              # React + nginx-unprivileged (Dockerfile, nginx.conf)
│   ├── AI_Models/             # Flask + gunicorn + 7 models (Dockerfile)
│   ├── docker-compose.yml     # local stack: mongo, ai, backend, frontend
│   └── .env.example           # variable names only, no values
├── k8s/                       # ConfigMap, mongo, ai, backend, frontend, ingress
├── argocd/application.yaml    # ArgoCD Application watching k8s/
├── aws/storageclass-gp3.yaml  # EBS gp3 default StorageClass (AWS only)
├── monitoring/                # Prometheus/Grafana values and alert rules
├── terraform/
│   ├── bootstrap/             # S3 state bucket (run once, local state)
│   └── envs/dev/              # VPC, EKS, ECR, GitHub OIDC
└── docs/                      # architecture diagrams
```

---

## Run it

### 1. Locally with Docker Compose

```bash
cd EMS
cp .env.example .env          # then fill JWT_SECRET and GEMINI_API_KEY
docker compose up --build
```

Open <http://localhost:3000>. The backend is on port 5000 and the AI service on 8001.
`docker compose down` keeps the database volume; `docker compose down -v` deletes it.

### 2. On Kubernetes with kind

Requirements: Docker, `kind`, `kubectl`. About 4 GB of free memory is the practical minimum.

```bash
kind create cluster --name ems
kubectl create namespace ems

# Secrets are never stored in Git: create them from your own values.
kubectl create secret generic ems-secrets -n ems \
  --from-literal=MONGODB_URL=mongodb://mongo:27017/ems \
  --from-literal=JWT_SECRET=<your-jwt-secret> \
  --from-literal=GEMINI_API_KEY=<your-gemini-key>

# Ingress controller (kind variant). kind needs this node label for it to schedule.
kubectl apply -f https://raw.githubusercontent.com/kubernetes/ingress-nginx/controller-v1.12.1/deploy/static/provider/kind/deploy.yaml
kubectl label node ems-control-plane ingress-ready=true
kubectl wait -n ingress-nginx --for=condition=ready pod \
  --selector=app.kubernetes.io/component=controller --timeout=300s

# Application
kubectl apply -f k8s/ConfigMap.yml -f k8s/mongo.yaml
kubectl apply -f k8s/ai.yaml -f k8s/backend.yaml -f k8s/frontend.yaml -f k8s/ingress.yaml

# Reach it from your machine, then open http://localhost:8082
kubectl port-forward -n ingress-nginx svc/ingress-nginx-controller 8082:80
```

Set `FRONTEND_URL` in the ConfigMap to the address you browse (for example `http://localhost:8082`),
then `kubectl rollout restart deployment/backend -n ems`, because Pods read ConfigMap values only at start.

The image tags in `k8s/*.yaml` are commit SHAs produced by CI. Replace them with SHAs from your own
green CI run if you fork this repository.

### 3. GitOps with ArgoCD

```bash
kubectl create namespace argocd
kubectl apply -n argocd --server-side \
  -f https://raw.githubusercontent.com/argoproj/argo-cd/stable/manifests/install.yaml
kubectl apply -f argocd/application.yaml
```

Try the self-heal: `kubectl scale deployment frontend -n ems --replicas=5` and watch ArgoCD set it back to the
value in Git.

### 4. AWS with Terraform

Requirements: Terraform 1.10 or newer, AWS credentials. **This creates billable resources** (EKS control plane,
NAT gateway, nodes). Apply to test, then destroy.

```bash
# 1) State bucket, once
cd terraform/bootstrap
terraform init && terraform apply       # note the bucket name it prints

# 2) Put that bucket name in terraform/envs/dev/versions.tf, then:
cd ../envs/dev
terraform init
terraform plan -var="kubernetes_version=<current EKS version>" -out=tfplan
terraform apply tfplan

# 3) Connect and deploy
aws eks update-kubeconfig --region ap-south-1 --name ems-dev
kubectl apply -f ../../../aws/storageclass-gp3.yaml     # then follow section 2 from "Application"
```

Check supported versions first, because extended support costs several times more:

```bash
aws eks describe-cluster-versions --region ap-south-1 \
  --query "clusterVersions[?status=='STANDARD_SUPPORT'].[clusterVersion,endOfStandardSupportDate]" --output table
```

**Tear down in this order**, otherwise the VPC deletion hangs on resources Kubernetes created:

```bash
kubectl delete namespace ems          # removes the PVC and its EBS volume
kubectl get pv                        # wait until empty
kubectl delete -f <the ingress-nginx manifest you installed>
cd terraform/envs/dev && terraform destroy -var="kubernetes_version=<same version>"
```

---

## Security measures

- **Containers:** multi-stage builds, non-root users, `.dockerignore` keeps secrets and `.git` out of images,
  npm removed from the runtime image, OS packages upgraded.
- **Pods:** `runAsNonRoot`, `allowPrivilegeEscalation: false`, all capabilities dropped, read-only root filesystem
  on the backend, CPU and memory requests and limits, readiness, liveness and startup probes.
- **Supply chain:** Trivy gate before every push, weekly no-cache rescan, immutable commit-SHA tags,
  least-privilege workflow permissions (`contents: read`, `packages: write` only where needed).
- **Secrets:** never in Git. `.env` is ignored; Kubernetes Secrets are created by command.
- **Cloud:** remote Terraform state in S3 (versioned, encrypted, not public, native locking); GitHub OIDC role limited
  to this repository's `main` branch and to pushing images; EKS nodes in private subnets.

---

## Project status and known limitations

| Area | Status |
|---|---|
| Docker images, Compose stack | Done and verified |
| CI: build, Trivy scan, push to GHCR | Done and verified |
| Kubernetes on kind (all workloads, probes, ingress, stickiness) | Done and verified |
| ArgoCD GitOps | Done and verified (Healthy and Synced) |
| Terraform (state, VPC, EKS, ECR, OIDC) | Validated and planned; applied once for a test on EKS (Pods healthy, PVC on EBS), then destroyed |
| Weekly rescan workflow | Written, not yet run |
| Monitoring (`monitoring/`) | Written, **not deployed**: the local VM did not have enough memory |
| Public load balancer on AWS | Blocked by an AWS account restriction during the test; the app was reached through `kubectl port-forward` |

Known gaps, listed honestly:

- **No automated tests** in the application, so CI proves the images build and are scan-clean, not that the code is correct.
- **Socket.IO** uses sticky sessions. It works with two replicas for the handshake, but broadcasting across Pods needs a Redis adapter.
- **Pickled ML models** tie the AI image to scikit-learn 1.8.0. Retraining in a pinned environment is the long-term fix.
- **MongoDB in the cluster has no authentication** and exists for local and test use. Production should use MongoDB Atlas.
- **No application-level metrics** (no `/metrics` endpoint), so monitoring would show cluster metrics only.
- **NetworkPolicies are not written**, and kind's default network plugin would not enforce them.
- Not yet done: pinning GitHub Actions by commit SHA, pinning the remaining Python dependencies, pushing images to ECR from CI through the OIDC role, and automatically updating image tags for GitOps.

## Troubleshooting notes (things that actually went wrong)

| Symptom | Cause | Fix |
|---|---|---|
| `mongo-0` in CrashLoopBackOff while MongoDB was healthy | Liveness probe ran `mongosh`, which timed out under the CPU limit | `tcpSocket` probes plus a `startupProbe` |
| Backend `EAI_AGAIN mongo` | No `mongo` Service existed | Added the headless Service and StatefulSet |
| AI image: `No module named 'preprocessing'` | `.dockerignore` excluded a file the pickled models import | Removed it from `.dockerignore` |
| AI image: `_loss` / `InconsistentVersionWarning` | scikit-learn version differed from training | Pinned `scikit-learn==1.8.0` |
| Frontend `npm ci` failed | Lock file from npm 11, image has npm 10 | Regenerated the lock inside the image's Node |
| Ingress controller `Pending` on kind | Node lacked the `ingress-ready=true` label | Labelled the node |
| `/socket.io` Ingress rejected | `Prefix` paths cannot contain a dot | `pathType: ImplementationSpecific` |
| Browser blank while `curl` worked (WSL) | `wslrelay` resets `port-forward` connections | `port-forward --address 0.0.0.0` and use the WSL IP |
| `kubectl` TLS handshake timeouts | Docker VM out of memory and thrashing | Freed memory, avoided running two stacks |
| AWS Service stuck `<pending>` | `OperationNotPermitted`: account cannot create load balancers | Tested through `port-forward`; account issue is outside the code |
