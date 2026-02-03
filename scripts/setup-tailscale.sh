#!/bin/bash
set -e

MINIKUBE_IP=$(minikube ip)

echo "Minikube IP: $MINIKUBE_IP"
echo ""
echo "To expose via Tailscale Funnel:"
echo "1. Run: sudo tailscale serve --bg $MINIKUBE_IP:80"
echo "2. Run: tailscale funnel 443 on"
echo ""
echo "Your apps will be available at:"
echo "  https://<machine-name>.<tailnet>.ts.net"
