# Homelab Infrastructure Architecture

## Overview

This repository contains the base infrastructure for running applications on a local Kubernetes cluster using minikube, with public access via Tailscale Funnel.

## Architecture Diagram

```
┌─────────────────────────────────────────────────────────────────┐
│                        GitHub Repos                              │
├─────────────────────────────────────────────────────────────────┤
│  homelab-infra          portfolio           (future apps)       │
│  ├── k8s base           ├── src/            ├── blog/           │
│  ├── ingress            ├── Dockerfile      ├── api-tools/      │
│  ├── namespaces         └── k8s/            └── projects/       │
│  └── scripts                overlay                              │
└─────────────────────────────────────────────────────────────────┘
                              │
                              ▼
┌─────────────────────────────────────────────────────────────────┐
│                     Local Machine                                │
├─────────────────────────────────────────────────────────────────┤
│  minikube cluster                                                │
│  ├── ingress-nginx (shared)                                     │
│  ├── ns: portfolio    → portfolio.varma.ts.net                  │
│  ├── ns: blog         → blog.varma.ts.net (future)              │
│  └── ns: api          → api.varma.ts.net (future)               │
└─────────────────────────────────────────────────────────────────┘
                              │
                              ▼
┌─────────────────────────────────────────────────────────────────┐
│                    Tailscale Funnel                              │
│  *.varma.ts.net → minikube ingress → apps                       │
└─────────────────────────────────────────────────────────────────┘
```

## Components

### Minikube Cluster

- **Driver**: Docker
- **Resources**: 2 CPUs, 4GB RAM, 20GB disk
- **Addons**: ingress, metrics-server

### Ingress Controller

The cluster uses NGINX Ingress Controller (via minikube addon) to route traffic to applications based on hostname.

### Kustomize Base

The `k8s/base/` directory contains reusable templates that applications can extend:

- `namespace.yaml` - Namespace template
- `deployment.yaml` - Base deployment with resource limits and health checks
- `service.yaml` - ClusterIP service template
- `ingress.yaml` - Ingress template with NGINX annotations

### Tailscale Funnel

Tailscale Funnel exposes the minikube cluster to the internet:

1. `tailscale serve` proxies traffic to minikube's IP
2. `tailscale funnel` enables public access on port 443

## Resource Allocation

| Component | CPU | Memory |
|-----------|-----|--------|
| minikube | 2 cores | 4GB |
| ingress-nginx | 100m | 90Mi |
| Per app (typical) | 100m-500m | 128-256Mi |

With 4GB RAM, the cluster can comfortably run 3-4 lightweight applications.

## Directory Structure

```
homelab-infra/
├── scripts/           # Setup and teardown scripts
├── k8s/
│   ├── base/         # Reusable Kustomize base
│   ├── infrastructure/
│   │   ├── ingress-nginx/
│   │   └── namespaces/
│   └── overlays/     # Environment-specific configs
│       ├── local/
│       └── prod/
├── docs/
├── Makefile
└── README.md
```
