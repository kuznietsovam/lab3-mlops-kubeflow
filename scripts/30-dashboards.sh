#!/usr/bin/env bash
# Item 5*: dashboards. (a) Traefik dashboard (bundled with k3s), (b) Kubernetes Dashboard (Helm), (c) KFP UI via Ingress.
export TARGET=kfp; source "$(dirname "$0")/lib.sh"; cd "$LAB_DIR"
step "Traefik dashboard (k3s ships Traefik): enable via HelmChartConfig + IngressRoute traefik.localhost"
cmd kubectl apply -f k8s/medium/dashboards-traefik.yaml
step "Kubernetes Dashboard (official Helm chart)"
cmd helm repo add kubernetes-dashboard https://kubernetes-retired.github.io/dashboard/ --force-update
cmd helm upgrade --install kubernetes-dashboard kubernetes-dashboard/kubernetes-dashboard \
    --namespace kubernetes-dashboard --create-namespace --wait --timeout 8m -f k8s/medium/dashboard-values.yaml
cmd kubectl apply -f k8s/medium/dashboards-ingress.yaml
echo "Kubernetes Dashboard login needs a secure context (cookie): kubectl -n kubernetes-dashboard port-forward svc/kubernetes-dashboard-kong-proxy 18443:443  ->  https://localhost:18443"
echo "token: kubectl -n kubernetes-dashboard create token dashboard-admin"
