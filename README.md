# Homelab Infrastructure

Base infrastructure for running applications on a local Kubernetes cluster with public access via Tailscale Funnel.

## Quick Start

```bash
# One-time setup
make setup

# Deploy infrastructure (namespaces)
make deploy-infra

# Check status
make status

# Get Tailscale instructions
make tunnel-info

# Stop cluster
make stop

# Full teardown
make teardown
```

## Architecture

```
┌──────────────────────────────────────────────────────┐
│                  Local Machine                        │
├──────────────────────────────────────────────────────┤
│  minikube cluster                                     │
│  ├── ingress-nginx (shared)                          │
│  ├── ns: portfolio    → portfolio.varma.ts.net       │
│  ├── ns: blog         → blog.varma.ts.net (future)   │
│  └── ns: api          → api.varma.ts.net (future)    │
└──────────────────────────────────────────────────────┘
                         │
                         ▼
┌──────────────────────────────────────────────────────┐
│                 Tailscale Funnel                      │
│  *.varma.ts.net → minikube ingress → apps            │
└──────────────────────────────────────────────────────┘
```

## Structure

```
homelab-infra/
├── scripts/
│   ├── setup-minikube.sh    # Initialize cluster
│   ├── setup-tailscale.sh   # Tailscale instructions
│   └── teardown.sh          # Clean shutdown
├── k8s/
│   ├── base/                # Reusable Kustomize templates
│   ├── infrastructure/      # Shared infrastructure
│   │   ├── ingress-nginx/
│   │   └── namespaces/
│   └── overlays/            # Environment configs
│       ├── local/
│       └── prod/
├── docs/
│   ├── architecture.md
│   └── adding-new-app.md
├── Makefile
└── README.md
```

## Adding Applications

Applications are deployed using Kustomize overlays that reference the base templates in this repo.

See [docs/adding-new-app.md](docs/adding-new-app.md) for detailed instructions.

## Requirements

- Docker
- minikube
- kubectl
- Tailscale (for public access)

## Resource Usage

| Component | CPU | Memory |
|-----------|-----|--------|
| minikube base | 2 cores | 4GB |
| ingress-nginx | 100m | 90Mi |
| Per app | ~200m | ~256Mi |
