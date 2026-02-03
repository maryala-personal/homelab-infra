# Adding a New Application

This guide explains how to add a new application to the homelab infrastructure.

## Prerequisites

- minikube running (`make status` to verify)
- `kubectl` configured
- Application source code ready

## Steps

### 1. Create Namespace

Add a new namespace file in `k8s/infrastructure/namespaces/`:

```yaml
# k8s/infrastructure/namespaces/myapp.yaml
apiVersion: v1
kind: Namespace
metadata:
  name: myapp
  labels:
    app: myapp
    managed-by: kustomize
```

Update the kustomization to include it:

```yaml
# k8s/infrastructure/namespaces/kustomization.yaml
resources:
  - portfolio.yaml
  - myapp.yaml  # Add this line
```

Apply the change:

```bash
kubectl apply -k k8s/infrastructure/
```

### 2. Create Application Repository

Create a new repository with this structure:

```
myapp/
├── src/                 # Application source
├── Dockerfile
├── docker-compose.yml   # Local development
└── k8s/
    ├── kustomization.yaml
    ├── deployment-patch.yaml
    ├── ingress-patch.yaml
    └── configmap.yaml
```

### 3. Create Kustomize Overlay

In your app's `k8s/kustomization.yaml`:

```yaml
apiVersion: kustomize.config.k8s.io/v1beta1
kind: Kustomization

# Reference the homelab-infra base
# Assumes repos are cloned as siblings
resources:
  - ../../homelab-infra/k8s/base

namespace: myapp

namePrefix: myapp-

patches:
  - path: deployment-patch.yaml
  - path: ingress-patch.yaml

configMapGenerator:
  - name: myapp-config
    literals:
      - APP_ENV=production

images:
  - name: app
    newName: myapp
    newTag: latest
```

### 4. Create Deployment Patch

`k8s/deployment-patch.yaml`:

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
        envFrom:
        - configMapRef:
            name: myapp-config
```

### 5. Create Ingress Patch

`k8s/ingress-patch.yaml`:

```yaml
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: app
spec:
  rules:
  - host: myapp.local
    http:
      paths:
      - path: /
        pathType: Prefix
        backend:
          service:
            name: myapp-app
            port:
              number: 80
```

### 6. Build and Deploy

```bash
# Build image in minikube's Docker
eval $(minikube docker-env)
docker build -t myapp:latest .

# Deploy
kubectl apply -k k8s/

# Verify
kubectl get pods -n myapp
kubectl get ingress -n myapp
```

### 7. Configure Local Access

Add to `/etc/hosts`:

```bash
echo "$(minikube ip) myapp.local" | sudo tee -a /etc/hosts
```

Test:

```bash
curl http://myapp.local
```

### 8. Configure Tailscale (Optional)

If you want public access, configure Tailscale Funnel to route the subdomain.

## Checklist

- [ ] Namespace created in homelab-infra
- [ ] Application repository created
- [ ] Dockerfile builds successfully
- [ ] Kustomize overlay configured
- [ ] Pod running: `kubectl get pods -n myapp`
- [ ] Service accessible: `curl http://myapp.local`

## Troubleshooting

### Pod not starting

```bash
kubectl describe pod -n myapp
kubectl logs -n myapp <pod-name>
```

### Ingress not routing

```bash
kubectl describe ingress -n myapp
kubectl logs -n ingress-nginx -l app.kubernetes.io/component=controller
```

### Image not found

Ensure you built the image in minikube's Docker context:

```bash
eval $(minikube docker-env)
docker images | grep myapp
```
