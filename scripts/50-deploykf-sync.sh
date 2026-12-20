#!/usr/bin/env bash
# Sync the deployKF applications in sync-wave order WITHOUT the argocd CLI (only kubectl): this is what
# `argocd app sync` / deployKF's sync_argocd_apps.sh do - set Application.operation.sync and wait for Healthy.
#   ./50-deploykf-sync.sh            sync everything in order
#   ./50-deploykf-sync.sh status     print table
export TARGET=dkf; source "$(dirname "$0")/lib.sh"; cd "$LAB_DIR"
NS=argocd; WAVE_TIMEOUT="${WAVE_TIMEOUT:-1500}"; RETRIES="${RETRIES:-3}"
tbl() { kubectl -n $NS get applications -o custom-columns='NAME:.metadata.name,WAVE:.metadata.annotations.argocd\.argoproj\.io/sync-wave,SYNC:.status.sync.status,HEALTH:.status.health.status,OP:.status.operationState.phase' --sort-by=.metadata.name; }
[ "${1:-}" = status ] && { tbl; exit 0; }

app_field() { kubectl -n $NS get app "$1" -o jsonpath="$2" 2>/dev/null; }
trigger() { # $1 = app
  local app=$1 opts
  kubectl -n $NS annotate app "$app" argocd.argoproj.io/refresh=hard --overwrite >/dev/null
  opts=$(kubectl -n $NS get app "$app" -o json | "$VENV_PY" -c 'import json,sys; a=json.load(sys.stdin); print(json.dumps((a["spec"].get("syncPolicy") or {}).get("syncOptions") or []))' 2>/dev/null || echo '[]')
  kubectl -n $NS patch app "$app" --type merge -p "{\"operation\":{\"initiatedBy\":{\"username\":\"lab3-script\"},\"sync\":{\"prune\":false,\"syncOptions\":$opts}}}" >/dev/null
}
wait_app() { # $1 = app ; returns 0 if Synced+Healthy
  local app=$1 t=0 phase sync health
  while [ $t -lt "$WAVE_TIMEOUT" ]; do
    phase=$(app_field "$app" '{.status.operationState.phase}'); sync=$(app_field "$app" '{.status.sync.status}'); health=$(app_field "$app" '{.status.health.status}')
    if [ -z "$(app_field "$app" '{.operation}')" ]; then
      [ "$phase" = Failed ] || [ "$phase" = Error ] && return 1
      [ "$sync" = Synced ] && [ "$health" = Healthy ] && return 0
    fi
    sleep 8; t=$((t+8))
  done
  return 2
}
# order: wave ascending, name ascending; app-of-apps first (no wave)
waves=$(kubectl -n $NS get applications -o jsonpath='{range .items[*]}{.metadata.annotations.argocd\.argoproj\.io/sync-wave}{"\n"}{end}' | grep -v '^$' | sort -n | uniq)
for w in $waves; do
  apps=$(kubectl -n $NS get applications -o jsonpath="{range .items[?(@.metadata.annotations.argocd\.argoproj\.io/sync-wave==\"$w\")]}{.metadata.name}{\"\\n\"}{end}")
  step "sync-wave $w: $(echo $apps | tr '\n' ' ')"
  for a in $apps; do
    n=0; until [ $n -ge "$RETRIES" ]; do
      n=$((n+1)); echo "[wave $w] $a: sync attempt $n"; trigger "$a"
      if wait_app "$a"; then ok "$a Synced/Healthy"; break; fi
      echo "  $a not healthy yet: $(app_field "$a" '{.status.operationState.message}' | cut -c1-300)"
      [ $n -ge "$RETRIES" ] && { tbl; fail "$a failed after $RETRIES attempts"; }
      sleep 10
    done &
  done
  wait
  for a in $apps; do [ "$(app_field "$a" '{.status.sync.status}')" = Synced ] && [ "$(app_field "$a" '{.status.health.status}')" = Healthy ] || { tbl; fail "wave $w: $a is not Synced/Healthy"; }; done
done
step "Final status"; tbl
