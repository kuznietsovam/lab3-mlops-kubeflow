#!/usr/bin/env bash
# Runs the ML pipeline WITHOUT a cluster using the KFP local runner (kfp.local.SubprocessRunner),
# inside a Linux container (python:3.12). Equivalent of the "Playground / Colab" tutorial, but local.
set -Eeuo pipefail
export MSYS_NO_PATHCONV=1 MSYS2_ARG_CONV_EXCL='*'
LAB="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
command -v cygpath >/dev/null 2>&1 && LAB="$(cygpath -m "$LAB")"
docker run --rm -v "$LAB/pipeline:/work" -w /work python:3.12-slim bash -c '
  pip install -q -r requirements.txt 2>&1 | tail -1
  python -c "import kfp, sys; print(\"kfp\", kfp.__version__, \"python\", sys.version.split()[0])"
  python run_local.py
'
