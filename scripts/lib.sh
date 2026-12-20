#!/usr/bin/env bash
# Common settings for Lab 3 scripts (Linux / macOS / WSL / Git Bash)
set -Eeuo pipefail
export MSYS_NO_PATHCONV=1 MSYS2_ARG_CONV_EXCL='*'
LAB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# which cluster a script works with: kfp (medium level) | dkf (high level, ArgoCD + deployKF)
TARGET="${TARGET:-kfp}"
case "$TARGET" in
  kfp) CLUSTER=lab3-kfp ;;
  dkf) CLUSTER=lab3-dkf ;;
  *) echo "TARGET must be kfp or dkf" >&2; exit 2 ;;
esac
export KUBECONFIG="$LAB_DIR/.kube/$CLUSTER.yaml"
if command -v cygpath >/dev/null 2>&1; then KUBECONFIG="$(cygpath -m "$KUBECONFIG")"; export KUBECONFIG; fi
VENV_PY="$LAB_DIR/.venv/bin/python"; [ -x "$VENV_PY" ] || VENV_PY="$LAB_DIR/.venv/Scripts/python"
[ -x "$VENV_PY" ] || VENV_PY=python3

step() { printf '\n\033[1;36m==> %s\033[0m\n' "$*"; }
ok()   { printf '\033[1;32m[ OK ]\033[0m %s\n' "$*"; }
fail() { printf '\033[1;31m[FAIL]\033[0m %s\n' "$*" >&2; exit 1; }
cmd()  { printf '\033[2m$ %s\033[0m\n' "$*"; "$@"; }
retry() { local limit=$1; shift; local t=0; until "$@" >/dev/null 2>&1; do t=$((t+3)); [ "$t" -ge "$limit" ] && return 1; sleep 3; done; }
