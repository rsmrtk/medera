#!/usr/bin/env bash
# PITR restore into an empty instance, then verification. Runs in the cluster as ServiceAccount restore-test.
set -euo pipefail
SRC=medera-db
DST=medera-db-restore-test

cleanup() {
  kubectl delete mariadb "$DST" --ignore-not-found --wait=true >/dev/null
  kubectl delete pvc "storage-$DST-0" "storage-$DST-1" --ignore-not-found >/dev/null
}
trap cleanup EXIT
cleanup

# q <pod> <SQL>: the root password comes from the container env and never appears in the command
# shellcheck disable=SC2016 # $MARIADB_ROOT_PASSWORD and $0 must expand in the pod, not here
q() { kubectl exec "$1" -c mariadb -- sh -c 'mariadb -uroot -p"$MARIADB_ROOT_PASSWORD" -N -B -e "$0"' "$2"; }

primary=$(kubectl get mariadb "$SRC" -o jsonpath='{.status.currentPrimary}')
# The newest canary row must become recoverable: close the binlog and wait for the agent to archive it
want=$(q "$primary" "SELECT COALESCE(DATE_FORMAT(MAX(ts),'%Y-%m-%dT%H:%i:%sZ'),'') FROM dr_canary.marker")
[ -n "$want" ] || { echo "FAIL: dr_canary.marker has no rows, the canary is not working"; exit 1; }
q "$primary" "FLUSH BINARY LOGS" >/dev/null
T=""
for _ in $(seq 1 90); do
  T=$(kubectl get pitr "$SRC" -o jsonpath='{.status.lastRecoverableTime}')
  [ -n "$T" ] && [[ ! "$T" < "$want" ]] && break
  sleep 10
done
[ -n "$T" ] && [[ ! "$T" < "$want" ]] || { echo "FAIL: lastRecoverableTime ($T) did not reach $want within 15 min"; exit 1; }
backup_time=$(kubectl get physicalbackup "$SRC" -o jsonpath='{.status.lastScheduleTime}')
echo "recovery target: $T (last full backup: $backup_time)"

start=$(date +%s)
kubectl get mariadb "$SRC" -o json | jq --arg t "$T" --arg n "$DST" --arg s "$SRC" '{
  apiVersion, kind,
  metadata: {name: $n, labels: {"medera/purpose": "restore-test"}},
  # Binlog replay is done by the agent, which exists only in the replication topology (at least 2 replicas)
  spec: ((.spec | {image, rootPasswordSecretKeyRef, myCnf, resources, podSecurityContext, securityContext,
                   volumes, volumeMounts,
                   replication: {enabled: true, agent: .replication.agent, initContainer: .replication.initContainer},
                   tls: {enabled: true, required: true,
                   serverCertIssuerRef: .tls.serverCertIssuerRef, clientCertIssuerRef: .tls.clientCertIssuerRef}})
        + {replicas: 2, storage: {size: .spec.storage.size},
           bootstrapFrom: {pointInTimeRecoveryRef: {name: $s}, targetRecoveryTime: $t,
             restoreJob: {resources: {requests: {cpu: "100m", memory: "128Mi"}, limits: {memory: "1Gi"}}}}})
}' | kubectl apply -f - >/dev/null
# Ready turns True before binlog replay; BinlogsReplayed is what marks the end of the restore
kubectl wait "mariadb/$DST" --for=condition=BinlogsReplayed --timeout=40m >/dev/null
kubectl wait "mariadb/$DST" --for=condition=Ready --timeout=10m >/dev/null
rto=$(( $(date +%s) - start ))

fail=0
# check <name> <table> <id column> <time column>
check() {
  local max cnt src_cnt last
  read -r max cnt last <<<"$(q "$DST-0" "SELECT COALESCE(MAX($3),0), COUNT(*), COALESCE(DATE_FORMAT(MAX($4),'%Y-%m-%dT%H:%i:%sZ'),'-') FROM $2")"
  src_cnt=$(q "$primary" "SELECT COUNT(*) FROM $2 WHERE $3 <= $max")
  if [ "$cnt" -gt 0 ] && [ "$cnt" = "$src_cnt" ]; then
    echo "OK    $1: restored $cnt rows, source has $src_cnt up to the same id, last record $last"
  else
    echo "FAIL  $1: restored $cnt, source has $src_cnt"; fail=1
  fi
  LAST=$last
}
check "canary dr_canary.marker" dr_canary.marker id ts
canary_last=$LAST
if [ "$(q "$primary" "SELECT COUNT(*) FROM information_schema.tables WHERE table_schema='openmrs' AND table_name='patient'")" = 1 ]; then
  check "openmrs.patient" openmrs.patient patient_id date_created
else
  echo "SKIP  openmrs.patient: table does not exist yet (OpenMRS is not deployed)"
fi

if [[ "$canary_last" > "$backup_time" ]]; then
  echo "OK    binlog replayed: the last canary row ($canary_last) is newer than the full backup"
else
  echo "FAIL  binlog not replayed: the last canary row ($canary_last) is not newer than the backup ($backup_time)"; fail=1
fi
# busybox date cannot parse ISO with T, hence the "YYYY-MM-DD HH:MM:SS" format
last_s=${canary_last/T/ }
rpo=$(( $(date -u +%s) - $(date -u -d "${last_s%Z}" +%s) ))
echo "RTO (instance creation to BinlogsReplayed and Ready): ${rto}s"
echo "RPO (now minus the last restored canary row): ${rpo}s; the canary writes and closes the binlog every 300s"
if [ $fail -ne 0 ]; then echo "FAIL: restore test"; exit 1; fi
echo "OK: restore test passed"
