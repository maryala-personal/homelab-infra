#!/bin/bash
set -e

echo "Stopping Tailscale serve..."
tailscale serve --bg off 2>/dev/null || true
tailscale funnel 443 off 2>/dev/null || true

echo "Stopping minikube..."
minikube stop

echo "Teardown complete!"
echo ""
echo "To delete the cluster entirely, run: minikube delete"
