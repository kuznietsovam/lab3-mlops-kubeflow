#!/usr/bin/env bash
# GitOps demo (high level): a change of the values inside the Application manifest -> OutOfSync -> sync -> Synced.
#   1) apply k8s/high/app-of-apps.change-team2.yaml (the "commit": adds Kubeflow profile team-2)
#   2) deploykf-app-of-apps becomes OutOfSync (the plugin renders different child Applications) -> sync -> Synced
#   3) child app dkf-core--deploykf-profiles-generator becomes OutOfSync -> sync -> Synced -> namespace team-2 appears
# Optional screenshots: export SHOTS=<dir> ARGO_PASSWORD=...  and run: kubectl -n argocd port-forward svc/argocd-server 18081:443
export TARGET=dkf; source "$(dirname "$0")/lib.sh"; cd "$LAB_DIR"
NS=argocd
st() { kubectl -n $NS get app "$@" -o custom-columns='NAME:.metadata.name,SYNC:.status.sync.status,HEALTH:.status.health.status' ; }
shot() { [ -n "${SHOTS:-}" ] && python scripts/shots_argocd.py "$SHOTS" "$1" deploykf-app-of-apps dkf-core--deploykf-profiles-generator >/dev/null 2>&1 || true; }
sync_app() { # patch operation and wait
  kubectl -n $NS annotate app "$1" argocd.argoproj.io/refresh=hard --overwrite >/dev/null
  kubectl -n $NS patch app "$1" --type merge -p '{"operation":{"initiatedBy":{"username":"lab3-demo"},"sync":{"prune":false,"syncOptions":["ServerSideApply=true"]}}}' >/dev/null
  for i in $(seq 1 60); do [ "$(kubectl -n $NS get app "$1" -o jsonpath='{.status.operationState.phase}')" = Succeeded ] && [ -z "$(kubectl -n $NS get app "$1" -o jsonpath='{.operation}')" ] && break; sleep 5; done
}
wait_status() { # app status
  for i in $(seq 1 40); do kubectl -n $NS annotate app "$1" argocd.argoproj.io/refresh=hard --overwrite >/dev/null; [ "$(kubectl -n $NS get app "$1" -o jsonpath='{.status.sync.status}')" = "$2" ] && return 0; sleep 4; done; return 1
}
step "BEFORE: all applications are Synced"; cmd st deploykf-app-of-apps dkf-core--deploykf-profiles-generator
cmd kubectl get profiles; shot 1-before
step "COMMIT: apply the changed Application manifest (values changed)"
cmd kubectl apply -f k8s/high/app-of-apps.change-team2.yaml
wait_status deploykf-app-of-apps OutOfSync && ok "deploykf-app-of-apps is OutOfSync"; cmd st deploykf-app-of-apps dkf-core--deploykf-profiles-generator; shot 2-outofsync-root
step "SYNC deploykf-app-of-apps"; sync_app deploykf-app-of-apps
wait_status deploykf-app-of-apps Synced && ok "deploykf-app-of-apps is Synced"
wait_status dkf-core--deploykf-profiles-generator OutOfSync && ok "child profiles-generator is OutOfSync"; cmd st deploykf-app-of-apps dkf-core--deploykf-profiles-generator; shot 3-outofsync-child
step "SYNC dkf-core--deploykf-profiles-generator"; sync_app dkf-core--deploykf-profiles-generator
wait_status dkf-core--deploykf-profiles-generator Synced && ok "child is Synced"
step "AFTER"; cmd st deploykf-app-of-apps dkf-core--deploykf-profiles-generator; cmd kubectl get profiles; cmd kubectl get ns team-1 team-1-prod team-2; shot 4-synced
