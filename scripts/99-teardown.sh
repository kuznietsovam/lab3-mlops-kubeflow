#!/usr/bin/env bash
source "$(dirname "$0")/lib.sh"
step "Delete cluster $CLUSTER"; k3d cluster delete "$CLUSTER" || true; rm -f "$KUBECONFIG"; ok clean
