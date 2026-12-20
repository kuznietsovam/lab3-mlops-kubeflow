#!/usr/bin/env bash
# High level: install Argo CD 2.10.11 + the deployKF plugin (vendored kustomization, Bitnami kubectl image fixed)
export TARGET=dkf; source "$(dirname "$0")/lib.sh"; cd "$LAB_DIR"
step "Namespace + Argo CD (kustomize build of k8s/high/argocd-install)"
kubectl get ns argocd >/dev/null 2>&1 || cmd kubectl create namespace argocd
cmd kubectl apply -n argocd --server-side --force-conflicts -k k8s/high/argocd-install
step "Wait for Argo CD"
for d in argocd-server argocd-repo-server argocd-redis argocd-applicationset-controller argocd-notifications-controller argocd-dex-server; do
  cmd kubectl -n argocd rollout status deploy/$d --timeout=420s
done
cmd kubectl -n argocd rollout status statefulset/argocd-application-controller --timeout=300s
cmd kubectl -n argocd get pods
step "Initial admin password is stored in the cluster secret (not printed):"
echo "kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d"
