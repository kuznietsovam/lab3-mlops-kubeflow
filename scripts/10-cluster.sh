#!/usr/bin/env bash
# Create (idempotently) the k3d cluster for the chosen TARGET (kfp = medium level, dkf = high level)
source "$(dirname "$0")/lib.sh"; cd "$LAB_DIR"
case "$TARGET" in kfp) CFG=k8s/medium/k3d-kfp.yaml ;; dkf) CFG=k8s/high/k3d-dkf.yaml ;; esac
mkdir -p "$(dirname "$KUBECONFIG")"
step "k3d cluster '$CLUSTER' ($CFG)"
if k3d cluster list 2>/dev/null | awk 'NR>1{print $1}' | grep -qx "$CLUSTER"; then ok "cluster exists"
else cmd k3d cluster create --config "$CFG" --kubeconfig-update-default=false --kubeconfig-switch-context=false --wait --timeout 300s; fi
k3d kubeconfig get "$CLUSTER" > "$KUBECONFIG"; chmod 600 "$KUBECONFIG" 2>/dev/null || true
cmd kubectl wait --for=condition=Ready node --all --timeout=180s
cmd kubectl get nodes -o wide
