# Homelab Infrastructure Implementation Guide

A comprehensive technical document covering the complete implementation of a self-hosted Kubernetes infrastructure with a Next.js portfolio application.

---

## Table of Contents

1. [Architecture Overview](#1-architecture-overview)
2. [Prerequisites & Tool Installation](#2-prerequisites--tool-installation)
3. [Infrastructure Code Deep Dive](#3-infrastructure-code-deep-dive)
4. [Kubernetes Deployment Flow](#4-kubernetes-deployment-flow)
5. [Networking & Port Forwarding](#5-networking--port-forwarding)
6. [Errors Encountered & Solutions](#6-errors-encountered--solutions)
7. [Testing Methodology](#7-testing-methodology)

---

## 1. Architecture Overview

### 1.1 The Goal

Build a scalable homelab infrastructure that can:
- Run multiple applications in isolated namespaces
- Use a single shared ingress controller for routing
- Be publicly accessible via Tailscale Funnel
- Follow GitOps principles with reusable templates

### 1.2 Architecture Diagram

```
┌─────────────────────────────────────────────────────────────────┐
│                        GitHub Repos                              │
├─────────────────────────────────────────────────────────────────┤
│  homelab-infra              portfolio                            │
│  ├── k8s/base/              ├── src/ (Next.js app)              │
│  │   ├── deployment.yaml    ├── Dockerfile                      │
│  │   ├── service.yaml       └── k8s/ (Kustomize overlay)        │
│  │   ├── ingress.yaml           ├── kustomization.yaml          │
│  │   └── namespace.yaml         ├── deployment-patch.yaml       │
│  ├── k8s/infrastructure/        └── ingress-patch.yaml          │
│  └── scripts/                                                    │
└─────────────────────────────────────────────────────────────────┘
                              │
                              ▼
┌─────────────────────────────────────────────────────────────────┐
│                     Local Machine (macOS)                        │
├─────────────────────────────────────────────────────────────────┤
│  Colima (Docker runtime)                                         │
│       │                                                          │
│       ▼                                                          │
│  minikube (Kubernetes cluster)                                   │
│  ├── kube-system namespace (core K8s components)                │
│  ├── ingress-nginx namespace (shared ingress controller)        │
│  └── portfolio namespace (application)                          │
│       ├── Deployment (portfolio-app)                            │
│       ├── Service (portfolio-app)                               │
│       └── Ingress (portfolio-app)                               │
└─────────────────────────────────────────────────────────────────┘
                              │
                              ▼
┌─────────────────────────────────────────────────────────────────┐
│                      Access Methods                              │
├─────────────────────────────────────────────────────────────────┤
│  1. kubectl port-forward → localhost:9001                       │
│  2. minikube tunnel + /etc/hosts → portfolio.local              │
│  3. Tailscale Funnel → https://machine.tailnet.ts.net (future)  │
└─────────────────────────────────────────────────────────────────┘
```

### 1.3 Why This Architecture?

| Decision | Rationale |
|----------|-----------|
| **Separate repos** | Infrastructure changes independently from app code |
| **Kustomize** | Native K8s tooling, no Helm complexity for simple apps |
| **Base + Overlay pattern** | Reuse templates across multiple apps |
| **minikube** | Lightweight, good for learning, includes addons |
| **Colima** | Open-source Docker runtime for macOS (no Docker Desktop license) |

---

## 2. Prerequisites & Tool Installation

### 2.1 Homebrew (Package Manager)

**Already installed at:** `/opt/homebrew/bin/brew`

Homebrew is the standard package manager for macOS. It manages installation, updates, and dependencies for command-line tools.

### 2.2 Docker Runtime: Colima

**What is it?**
Colima is a lightweight container runtime for macOS that provides Docker-compatible functionality without Docker Desktop. It uses Lima (Linux virtual machines on macOS) under the hood.

**Why Colima instead of Docker Desktop?**
- Open source (no licensing concerns)
- Lighter resource usage
- Command-line focused
- Uses Apple's Virtualization.framework (fast on Apple Silicon)

**Installation:**
```bash
brew install colima docker
```

This installs:
- `colima` - The VM manager that runs Linux containers
- `docker` - The Docker CLI client (talks to Colima's Docker daemon)

**Starting Colima:**
```bash
colima start --cpu 2 --memory 4 --disk 20
```

| Flag | Meaning |
|------|---------|
| `--cpu 2` | Allocate 2 CPU cores to the VM |
| `--memory 4` | Allocate 4GB RAM to the VM |
| `--disk 20` | Allocate 20GB disk space |

**What happens when Colima starts:**
1. Downloads a Linux VM image (first run only)
2. Creates a VM using Apple's Virtualization framework
3. Starts Docker daemon inside the VM
4. Creates a Unix socket at `~/.colima/docker.sock`
5. Sets up Docker CLI to use this socket

**Verification:**
```bash
docker version
# Shows both Client (CLI) and Server (daemon in Colima VM)
```

### 2.3 Kubernetes: minikube + kubectl

**What is minikube?**
minikube runs a single-node Kubernetes cluster locally. It's designed for development and learning.

**What is kubectl?**
kubectl is the Kubernetes command-line tool. It communicates with the Kubernetes API server to manage resources.

**Installation:**
```bash
brew install minikube kubectl
```

**Starting minikube:**
```bash
minikube start --driver=docker --cpus=2 --memory=3500 --disk-size=20g
```

| Flag | Meaning |
|------|---------|
| `--driver=docker` | Use Docker (Colima) to run the K8s node as a container |
| `--cpus=2` | Allocate 2 CPU cores to K8s |
| `--memory=3500` | Allocate 3.5GB RAM (had to reduce from 4GB due to Colima limits) |
| `--disk-size=20g` | Allocate 20GB disk |

**What happens when minikube starts:**
1. Pulls the minikube base image (`gcr.io/k8s-minikube/kicbase`)
2. Creates a Docker container running the K8s node
3. Installs K8s components (kubelet, API server, etcd, etc.)
4. Configures kubectl context (`~/.kube/config`)
5. Enables default addons (storage-provisioner)

**The minikube container architecture:**
```
┌─────────────────────────────────────────┐
│           Colima Linux VM               │
│  ┌───────────────────────────────────┐  │
│  │     minikube Docker container     │  │
│  │  ┌─────────────────────────────┐  │  │
│  │  │   Kubernetes Components     │  │  │
│  │  │  - kube-apiserver          │  │  │
│  │  │  - etcd                    │  │  │
│  │  │  - kube-scheduler          │  │  │
│  │  │  - kube-controller-manager │  │  │
│  │  │  - kubelet                 │  │  │
│  │  │  - kube-proxy              │  │  │
│  │  └─────────────────────────────┘  │  │
│  │  ┌─────────────────────────────┐  │  │
│  │  │   Application Pods          │  │  │
│  │  │  - portfolio-app           │  │  │
│  │  │  - ingress-nginx           │  │  │
│  │  └─────────────────────────────┘  │  │
│  └───────────────────────────────────┘  │
└─────────────────────────────────────────┘
```

### 2.4 Enabling Ingress Addon

```bash
minikube addons enable ingress
```

**What is an Ingress Controller?**
An Ingress Controller is a reverse proxy that routes external HTTP/HTTPS traffic to services inside the cluster based on rules (hostnames, paths).

**What this command does:**
1. Deploys NGINX Ingress Controller to `ingress-nginx` namespace
2. Creates the necessary ServiceAccount, RBAC rules
3. Deploys admission webhooks for validating Ingress resources

**Components created:**
```
ingress-nginx namespace:
├── ingress-nginx-controller (Deployment)
│   └── NGINX pod that handles traffic routing
├── ingress-nginx-admission-create (Job)
│   └── Creates TLS certificates for webhooks
└── ingress-nginx-admission-patch (Job)
    └── Patches webhook configurations
```

### 2.5 Node.js

**Installation:**
```bash
brew install node@20
```

**Why Node.js 20?**
- LTS (Long Term Support) version
- Required for Next.js 14
- Matches the Dockerfile base image

**Note:** node@20 is "keg-only" in Homebrew, meaning it's not symlinked to `/opt/homebrew/bin`. You need to add it to PATH:
```bash
export PATH="/opt/homebrew/opt/node@20/bin:$PATH"
```

---

## 3. Infrastructure Code Deep Dive

### 3.1 Repository Structure

```
homelab-infra/
├── scripts/
│   ├── setup-minikube.sh      # Cluster initialization
│   ├── setup-tailscale.sh     # Tailscale instructions
│   └── teardown.sh            # Clean shutdown
├── k8s/
│   ├── base/                  # Reusable templates
│   │   ├── kustomization.yaml
│   │   ├── namespace.yaml
│   │   ├── deployment.yaml
│   │   ├── service.yaml
│   │   └── ingress.yaml
│   ├── infrastructure/        # Cluster-wide resources
│   │   ├── kustomization.yaml
│   │   ├── ingress-nginx/
│   │   │   └── values.yaml
│   │   └── namespaces/
│   │       ├── kustomization.yaml
│   │       └── portfolio.yaml
│   └── overlays/              # Environment-specific
│       ├── local/
│       │   └── kustomization.yaml
│       └── prod/
│           └── kustomization.yaml
├── docs/
├── Makefile
└── README.md
```

### 3.2 Kustomize Explained

**What is Kustomize?**
Kustomize is a Kubernetes-native configuration management tool. It lets you customize YAML manifests without templates or variable substitution.

**Core Concepts:**

1. **Base**: A set of resources that can be reused
2. **Overlay**: Modifications applied on top of a base
3. **Patches**: Targeted modifications to specific fields

**How it works:**
```
base/                          overlay/
├── deployment.yaml    +      ├── kustomization.yaml
├── service.yaml       →      │   (references base)
└── kustomization.yaml        └── patches.yaml
                                    │
                                    ▼
                              Final manifests
                              (merged result)
```

### 3.3 Base Templates Deep Dive

#### 3.3.1 kustomization.yaml (Base)

```yaml
apiVersion: kustomize.config.k8s.io/v1beta1
kind: Kustomization

resources:
  - namespace.yaml
  - deployment.yaml
  - service.yaml
  - ingress.yaml

commonLabels:
  managed-by: kustomize
  environment: local
```

**Line-by-line explanation:**

| Line | Meaning |
|------|---------|
| `apiVersion: kustomize.config.k8s.io/v1beta1` | Kustomize API version |
| `kind: Kustomization` | This file is a Kustomization |
| `resources:` | List of YAML files to include |
| `commonLabels:` | Labels applied to ALL resources |
| `managed-by: kustomize` | Identifies how resources are managed |
| `environment: local` | Environment tag for filtering |

#### 3.3.2 namespace.yaml

```yaml
apiVersion: v1
kind: Namespace
metadata:
  name: app
```

**What is a Namespace?**
A Namespace is a virtual cluster within Kubernetes. It provides:
- Resource isolation (pods in different namespaces can't see each other by default)
- Resource quotas (limit CPU/memory per namespace)
- RBAC boundaries (permissions can be namespace-scoped)

**Why `name: app`?**
This is a template. The overlay will change this to `portfolio`, `blog`, etc.

#### 3.3.3 deployment.yaml

```yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: app
spec:
  replicas: 1
  selector:
    matchLabels:
      app: app
  template:
    metadata:
      labels:
        app: app
    spec:
      containers:
      - name: app
        image: app:latest
        imagePullPolicy: Never
        ports:
        - containerPort: 3000
        resources:
          requests:
            memory: "128Mi"
            cpu: "100m"
          limits:
            memory: "256Mi"
            cpu: "500m"
        livenessProbe:
          httpGet:
            path: /
            port: 3000
          initialDelaySeconds: 10
          periodSeconds: 10
        readinessProbe:
          httpGet:
            path: /
            port: 3000
          initialDelaySeconds: 5
          periodSeconds: 5
```

**Detailed breakdown:**

| Field | Purpose |
|-------|---------|
| `apiVersion: apps/v1` | API group for Deployments |
| `kind: Deployment` | Manages ReplicaSets which manage Pods |
| `replicas: 1` | Run exactly 1 pod |
| `selector.matchLabels` | How the Deployment finds its pods |
| `template` | Pod specification |
| `imagePullPolicy: Never` | Don't pull from registry, use local image |
| `containerPort: 3000` | Port the app listens on inside the container |

**Resource Requests vs Limits:**

```
requests:           limits:
  memory: "128Mi"     memory: "256Mi"
  cpu: "100m"         cpu: "500m"
```

| Concept | Meaning |
|---------|---------|
| **Requests** | Guaranteed minimum resources. Scheduler uses this to place pods. |
| **Limits** | Maximum resources. Container is killed/throttled if exceeded. |
| `100m` CPU | 100 millicores = 0.1 CPU cores |
| `128Mi` memory | 128 Mebibytes = ~134 MB |

**Probes Explained:**

```yaml
livenessProbe:
  httpGet:
    path: /
    port: 3000
  initialDelaySeconds: 10
  periodSeconds: 10
```

| Probe Type | Purpose | Failure Action |
|------------|---------|----------------|
| **livenessProbe** | Is the container alive? | Restart container |
| **readinessProbe** | Is the container ready for traffic? | Remove from Service endpoints |

| Setting | Meaning |
|---------|---------|
| `initialDelaySeconds: 10` | Wait 10s before first probe |
| `periodSeconds: 10` | Probe every 10 seconds |

#### 3.3.4 service.yaml

```yaml
apiVersion: v1
kind: Service
metadata:
  name: app
spec:
  type: ClusterIP
  selector:
    app: app
  ports:
  - port: 80
    targetPort: 3000
```

**What is a Service?**
A Service provides a stable network endpoint to access pods. Pods are ephemeral (can be recreated with new IPs), but Services have stable IPs and DNS names.

**Service Types:**

| Type | Description |
|------|-------------|
| `ClusterIP` | Internal-only IP, accessible within cluster |
| `NodePort` | Exposes on each node's IP at a static port |
| `LoadBalancer` | Creates external load balancer (cloud only) |

**Port mapping:**
```
Client → Service:80 → Pod:3000
         (port)       (targetPort)
```

**Selector:**
```yaml
selector:
  app: app
```
The Service routes traffic to pods with label `app: app`.

#### 3.3.5 ingress.yaml

```yaml
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: app
  annotations:
    nginx.ingress.kubernetes.io/ssl-redirect: "false"
spec:
  ingressClassName: nginx
  rules:
  - host: app.local
    http:
      paths:
      - path: /
        pathType: Prefix
        backend:
          service:
            name: app
            port:
              number: 80
```

**What is an Ingress?**
An Ingress defines rules for routing external HTTP/HTTPS traffic to Services.

**Annotations:**
```yaml
annotations:
  nginx.ingress.kubernetes.io/ssl-redirect: "false"
```
This tells NGINX not to redirect HTTP to HTTPS (useful for local dev).

**Rules breakdown:**
```yaml
rules:
- host: app.local           # Match requests to this hostname
  http:
    paths:
    - path: /               # Match all paths starting with /
      pathType: Prefix      # Prefix matching (not exact)
      backend:
        service:
          name: app         # Route to this Service
          port:
            number: 80      # On this port
```

**Traffic flow:**
```
Browser → http://app.local/
    │
    ▼
Ingress Controller (NGINX)
    │ Matches rule: host=app.local, path=/
    ▼
Service: app:80
    │ Selects pods with label app=app
    ▼
Pod: app:3000
```

### 3.4 Portfolio Overlay Deep Dive

#### 3.4.1 portfolio/k8s/kustomization.yaml

```yaml
apiVersion: kustomize.config.k8s.io/v1beta1
kind: Kustomization

resources:
  - ../../homelab-infra/k8s/base

namespace: portfolio

namePrefix: portfolio-

patches:
  - path: deployment-patch.yaml
  - path: ingress-patch.yaml

configMapGenerator:
  - name: portfolio-config
    literals:
      - NEXT_PUBLIC_SITE_URL=https://portfolio.varma.ts.net

images:
  - name: app
    newName: portfolio
    newTag: latest
```

**Kustomize transformations applied:**

| Transformation | Effect |
|----------------|--------|
| `namespace: portfolio` | All resources get `namespace: portfolio` |
| `namePrefix: portfolio-` | All resource names prefixed (e.g., `app` → `portfolio-app`) |
| `patches:` | Strategic merge patches applied |
| `configMapGenerator:` | Creates ConfigMap from literals |
| `images:` | Transforms image references |

**Image transformation:**
```yaml
images:
  - name: app           # Find containers with image "app"
    newName: portfolio  # Change to "portfolio"
    newTag: latest      # With tag "latest"
```

Before: `image: app:latest`
After: `image: portfolio:latest`

#### 3.4.2 deployment-patch.yaml

```yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: app
spec:
  template:
    spec:
      containers:
      - name: app
        env:
        - name: HOSTNAME
          value: "0.0.0.0"
        envFrom:
        - configMapRef:
            name: portfolio-config
```

**What is a Strategic Merge Patch?**
Kustomize uses strategic merge patches. Instead of replacing the entire resource, it merges your patch with the base:

```
Base deployment:              Patch:                    Result:
containers:                   containers:               containers:
- name: app                   - name: app               - name: app
  image: app:latest             env:                      image: app:latest
  ports:                        - name: HOSTNAME          ports:
  - containerPort: 3000           value: "0.0.0.0"        - containerPort: 3000
                                                          env:
                                                          - name: HOSTNAME
                                                            value: "0.0.0.0"
```

**Why HOSTNAME=0.0.0.0?**
This was a critical fix. See [Section 6.4](#64-next-js-server-binding-issue) for details.

#### 3.4.3 ingress-patch.yaml

```yaml
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: app
spec:
  rules:
  - host: portfolio.local
    http:
      paths:
      - path: /
        pathType: Prefix
        backend:
          service:
            name: portfolio-app
            port:
              number: 80
```

**Changes from base:**
- `host: app.local` → `host: portfolio.local`
- `service.name: app` → `service.name: portfolio-app` (matches the prefixed name)

---

## 4. Kubernetes Deployment Flow

### 4.1 Building the Docker Image

```bash
eval $(minikube docker-env)
docker build -t portfolio:latest .
```

**What does `eval $(minikube docker-env)` do?**

minikube runs its own Docker daemon inside the cluster. This command sets environment variables so your local `docker` CLI talks to minikube's Docker daemon instead of Colima's.

```bash
$ minikube docker-env
export DOCKER_TLS_VERIFY="1"
export DOCKER_HOST="tcp://127.0.0.1:55000"
export DOCKER_CERT_PATH="/Users/varmamaryala/.minikube/certs"
export MINIKUBE_ACTIVE_DOCKERD="minikube"
```

**Why build inside minikube?**
- Images are immediately available to pods
- No need to push to a registry
- `imagePullPolicy: Never` tells K8s not to try pulling from internet

### 4.2 Deploying Infrastructure

```bash
kubectl apply -k k8s/infrastructure/
```

**What `-k` does:**
The `-k` flag tells kubectl to process the directory as a Kustomization.

**What gets created:**
```
namespace/portfolio created
```

### 4.3 Deploying the Application

```bash
kubectl apply -k k8s/
```

**Resources created:**
```
namespace/portfolio configured
configmap/portfolio-portfolio-config-b88fmbbm4d created
service/portfolio-app created
deployment.apps/portfolio-app created
ingress.networking.k8s.io/portfolio-app created
```

**ConfigMap naming:**
Notice `portfolio-portfolio-config-b88fmbbm4d`. Kustomize adds a hash suffix to ConfigMaps. This ensures pods restart when ConfigMap contents change.

### 4.4 What Happens During Deployment

```
kubectl apply
    │
    ▼
API Server receives manifests
    │
    ▼
etcd stores desired state
    │
    ▼
Controller Manager detects new Deployment
    │
    ▼
Deployment Controller creates ReplicaSet
    │
    ▼
ReplicaSet Controller creates Pod
    │
    ▼
Scheduler assigns Pod to Node (minikube)
    │
    ▼
Kubelet on Node pulls image, starts container
    │
    ▼
Pod enters "Running" state
    │
    ▼
Service endpoints updated (Pod IP added)
    │
    ▼
Ingress Controller updates NGINX config
```

---

## 5. Networking & Port Forwarding

### 5.1 Kubernetes Networking Model

```
┌─────────────────────────────────────────────────────────────┐
│                    minikube Node                             │
│                    IP: 192.168.49.2                         │
│  ┌─────────────────────────────────────────────────────────┐│
│  │                    Pod Network                           ││
│  │                    CIDR: 10.244.0.0/16                  ││
│  │  ┌─────────────┐  ┌─────────────┐  ┌─────────────┐     ││
│  │  │ Pod A       │  │ Pod B       │  │ Pod C       │     ││
│  │  │ 10.244.0.5  │  │ 10.244.0.6  │  │ 10.244.0.7  │     ││
│  │  └─────────────┘  └─────────────┘  └─────────────┘     ││
│  └─────────────────────────────────────────────────────────┘│
│  ┌─────────────────────────────────────────────────────────┐│
│  │                  Service Network                         ││
│  │                  CIDR: 10.96.0.0/12                     ││
│  │  ┌─────────────────────┐                                ││
│  │  │ Service: portfolio  │                                ││
│  │  │ ClusterIP: 10.108.x │ ──────► Pod 10.244.0.6        ││
│  │  └─────────────────────┘                                ││
│  └─────────────────────────────────────────────────────────┘│
└─────────────────────────────────────────────────────────────┘
```

### 5.2 Why Port Forwarding is Needed

**The Problem:**
- minikube runs inside a Docker container (in Colima VM)
- The cluster network (10.244.x.x, 10.108.x.x) is not directly accessible from macOS
- Node IP (192.168.49.2) is also inside the Docker network

**Solutions:**

| Method | How it works | Pros | Cons |
|--------|--------------|------|------|
| **Port Forward** | kubectl creates tunnel from localhost to pod | Simple, no privileges | Must keep running |
| **minikube tunnel** | Creates routes to cluster network | Access via Service IPs | Requires sudo |
| **NodePort** | Exposes on node's IP:port | Direct access | Limited port range |

### 5.3 Port Forward Deep Dive

```bash
kubectl port-forward -n portfolio svc/portfolio-app 9001:80
```

**What this does:**

```
localhost:9001
    │
    │ (kubectl opens local socket)
    │
    ▼
kubectl process
    │
    │ (creates SPDY connection to API server)
    │
    ▼
Kubernetes API Server
    │
    │ (proxies to pod via kubelet)
    │
    ▼
Pod: portfolio-app:3000
```

**Breakdown:**
- `svc/portfolio-app` - Target the Service (which selects pods)
- `9001:80` - Local port 9001 → Service port 80 → Pod port 3000

### 5.4 minikube tunnel (Alternative)

```bash
minikube tunnel
```

**What it does:**
1. Creates a network route from macOS to the cluster CIDR
2. Requires sudo (modifies routing table)
3. Allows direct access to ClusterIP Services

**With tunnel + /etc/hosts:**
```
# /etc/hosts
127.0.0.1 portfolio.local
```

Now `http://portfolio.local` works directly.

---

## 6. Errors Encountered & Solutions

### 6.1 minikube Memory Error

**Error:**
```
X Exiting due to MK_USAGE: Docker Desktop has only 3905MB memory
but you specified 4096MB
```

**Cause:**
Colima was started with 4GB, but some overhead reduced available memory to ~3.9GB. minikube wanted exactly 4GB.

**Solution:**
```bash
# Changed from:
minikube start --memory=4096

# To:
minikube start --memory=3500
```

**Lesson:** Always leave headroom when allocating resources in nested virtualization.

### 6.2 Node.js Not in PATH

**Error:**
```
node not found
```

**Cause:**
Homebrew installed node@20 as "keg-only" (not symlinked) because it's a versioned formula.

**Solution:**
```bash
export PATH="/opt/homebrew/opt/node@20/bin:$PATH"
```

**Lesson:** Versioned Homebrew formulas (node@20, python@3.11) are keg-only. Check `brew info <formula>` for PATH instructions.

### 6.3 TypeScript Build Error (asChild prop)

**Error:**
```
Type error: Property 'asChild' does not exist on type
'IntrinsicAttributes & ButtonProps & RefAttributes<HTMLButtonElement>'.
```

**Cause:**
The Button component was used with `asChild` prop (a shadcn/ui pattern), but our custom Button didn't implement it.

```tsx
// This pattern requires asChild support:
<Button asChild>
  <a href="/link">Click me</a>
</Button>
```

**Solution:**
Replaced Button+asChild with direct anchor styling:

```tsx
// Before:
<Button size="lg" asChild>
  <a href="#contact">Get in Touch</a>
</Button>

// After:
<a
  href="#contact"
  className="inline-flex items-center justify-center rounded-lg
             font-medium transition-colors px-6 py-3 text-lg
             bg-primary text-primary-foreground hover:bg-primary/90"
>
  Get in Touch
</a>
```

**Lesson:** When using component patterns from UI libraries, ensure your implementation supports them or adapt the usage.

### 6.4 Next.js Server Binding Issue

**Error:**
```
error forwarding port 3000 to pod: Connection refused
```

**Debugging steps:**

1. **Check pod logs:**
```bash
kubectl logs -n portfolio deployment/portfolio-app
# Output showed server "Ready" - seemed fine
```

2. **Check what port the server was listening on:**
```bash
kubectl exec -n portfolio deployment/portfolio-app -- netstat -tlnp
# Output:
# tcp  0  0  10.244.0.6:3000  0.0.0.0:*  LISTEN
```

**Root Cause:**
Next.js standalone server was binding to the pod's IP (10.244.0.6) instead of all interfaces (0.0.0.0).

When you port-forward, kubectl tries to connect to `127.0.0.1:3000` inside the pod, but the server wasn't listening there.

**Why this happened:**
Next.js standalone mode uses the `HOSTNAME` environment variable. Without it, it binds to the hostname, which in Kubernetes resolves to the pod IP.

**Solution:**
Added environment variable in deployment-patch.yaml:

```yaml
env:
- name: HOSTNAME
  value: "0.0.0.0"
```

**Verification:**
```bash
kubectl exec -n portfolio deployment/portfolio-app -- netstat -tlnp
# After fix:
# tcp  0  0  0.0.0.0:3000  0.0.0.0:*  LISTEN
```

**Lesson:** Containerized web servers should bind to 0.0.0.0, not localhost or hostname. Always verify network binding when debugging connection issues.

### 6.5 Port Already in Use

**Error:**
```
unable to create listener: Error listen tcp4 127.0.0.1:8080:
bind: address already in use
```

**Cause:**
Previous port-forward processes were still running in background.

**Solution:**
Used a different port:
```bash
kubectl port-forward -n portfolio svc/portfolio-app 9001:80
```

**Better practice:**
```bash
# Find and kill existing port-forwards
lsof -i :8080
kill <PID>
```

### 6.6 sudo Required for /etc/hosts

**Error:**
```
sudo: a terminal is required to read the password
```

**Cause:**
Automated script tried to modify /etc/hosts without interactive terminal.

**Solution:**
Used port-forward instead, which doesn't require sudo.

**Alternative (manual):**
```bash
# Run manually with password prompt:
echo "127.0.0.1 portfolio.local" | sudo tee -a /etc/hosts
```

---

## 7. Testing Methodology

### 7.1 Test Levels

```
Level 1: Local Development
    npm run dev → http://localhost:3000
    │
Level 2: Docker Build
    docker build → docker run -p 3000:3000
    │
Level 3: Kubernetes Deployment
    kubectl apply → kubectl port-forward → http://localhost:9001
    │
Level 4: Ingress Routing
    minikube tunnel → http://portfolio.local
    │
Level 5: Public Access
    Tailscale Funnel → https://machine.ts.net
```

### 7.2 Verification Commands

**Cluster Health:**
```bash
minikube status
kubectl get nodes
kubectl get pods -A
```

**Application Status:**
```bash
kubectl get pods -n portfolio
kubectl get svc -n portfolio
kubectl get ingress -n portfolio
kubectl logs -n portfolio deployment/portfolio-app
```

**Network Debugging:**
```bash
# Check what's listening inside pod
kubectl exec -n portfolio deployment/portfolio-app -- netstat -tlnp

# Test service DNS resolution
kubectl run -it --rm debug --image=alpine -- nslookup portfolio-app.portfolio.svc.cluster.local

# Test service connectivity from inside cluster
kubectl run -it --rm debug --image=alpine -- wget -qO- http://portfolio-app.portfolio.svc.cluster.local
```

### 7.3 Quick Health Check Script

```bash
#!/bin/bash
echo "=== Cluster Status ==="
minikube status

echo -e "\n=== Pods ==="
kubectl get pods -n portfolio

echo -e "\n=== Services ==="
kubectl get svc -n portfolio

echo -e "\n=== Ingress ==="
kubectl get ingress -n portfolio

echo -e "\n=== Recent Logs ==="
kubectl logs -n portfolio deployment/portfolio-app --tail=10
```

---

## Summary

### What We Built

1. **Infrastructure Repository** (`homelab-infra`)
   - Reusable Kustomize base templates
   - Scripts for cluster lifecycle
   - Documentation

2. **Application Repository** (`portfolio`)
   - Next.js 14 portfolio site
   - Multi-stage Dockerfile
   - Kustomize overlay referencing infra base

3. **Running Services**
   - Colima (Docker runtime)
   - minikube (Kubernetes cluster)
   - NGINX Ingress Controller
   - Portfolio application

### Key Learnings

1. **Layered Architecture**: Separate infrastructure from applications
2. **Kustomize Pattern**: Base + Overlay for reusability
3. **Container Networking**: Bind to 0.0.0.0, not localhost
4. **Resource Planning**: Account for virtualization overhead
5. **Debugging**: Use netstat, logs, exec to diagnose issues

### Next Steps

1. Add Tailscale Funnel for public access
2. Set up GitHub Actions for CI/CD
3. Add monitoring (Prometheus/Grafana)
4. Deploy additional applications (blog, API)
