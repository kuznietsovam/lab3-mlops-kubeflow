#!/usr/bin/env bash
# FIX for 2026: Bitnami deleted docker.io/bitnami/* tags (Aug 2025). deployKF 0.1.5 still references them in generated
# manifests (kubectl Jobs: dex client secret generation, Kyverno cleanup CronJobs). The archived copies live in
# docker.io/bitnamilegacy/*. We pull them on the host, re-tag under the ORIGINAL name and import into the k3d nodes,
# so Kubernetes finds the image locally (imagePullPolicy IfNotPresent) and no manifest has to be edited.
export TARGET=dkf; source "$(dirname "$0")/lib.sh"
IMAGES=("${@:-kubectl:1.26.15-debian-12-r4 kubectl:1.26.4}")
[ $# -eq 0 ] && IMAGES=(kubectl:1.26.15-debian-12-r4 kubectl:1.26.4 minio:2024.5.10-debian-12-r2 minio-client:2024.5.9-debian-12-r0 os-shell:12-debian-12-r20)
for img in "${IMAGES[@]}"; do
  step "bitnamilegacy/$img -> bitnami/$img"
  cmd docker pull -q "bitnamilegacy/$img"
  cmd docker tag "bitnamilegacy/$img" "docker.io/bitnami/$img"
  cmd k3d image import "docker.io/bitnami/$img" -c "$CLUSTER" --mode direct
done
