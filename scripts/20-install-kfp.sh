#!/usr/bin/env bash
# MEDIUM level: install Kubeflow Pipelines (official kubeflow/pipelines manifests) on the k3d cluster.
export TARGET=kfp; source "$(dirname "$0")/lib.sh"; cd "$LAB_DIR"
KFP_VERSION="${KFP_VERSION:-2.18.3}"
SRC="$LAB_DIR/.cache/kfp-$KFP_VERSION"; command -v cygpath >/dev/null 2>&1 && SRC="$(cygpath -m "$SRC")"   # native git.exe needs C:/... paths
if [ ! -d "$SRC/manifests/kustomize" ]; then
  step "Fetch kubeflow/pipelines $KFP_VERSION (sparse: manifests/ only)"
  rm -rf "$SRC"; mkdir -p "$LAB_DIR/.cache"
  cmd git clone -q --depth 1 --branch "$KFP_VERSION" --filter=blob:none --sparse https://github.com/kubeflow/pipelines.git "$SRC"
  cmd git -C "$SRC" sparse-checkout set manifests
fi
K="$SRC/manifests/kustomize"
step "Kubeflow Pipelines $KFP_VERSION: cluster-scoped resources (CRDs)"
cmd kubectl apply -k "$K/cluster-scoped-resources"
cmd kubectl wait --for condition=established --timeout=120s crd/applications.app.k8s.io
KFP_ENV="${KFP_ENV:-platform-agnostic}"   # NOT env/dev: dev uses floating ':master' images that do not match the release manifests
step "Kubeflow Pipelines $KFP_VERSION: environment '$KFP_ENV' (images pinned to $KFP_VERSION; SeaweedFS, MySQL, API server, UI, Argo)"
cmd kubectl apply -k "$K/env/$KFP_ENV"
step "Waiting for all pods in namespace kubeflow"
retry 900 kubectl -n kubeflow wait --for=condition=Ready pod --all --timeout=10s || { kubectl -n kubeflow get pods; fail "pods not ready"; }
cmd kubectl -n kubeflow get pods
