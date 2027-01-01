#!/usr/bin/env bash
# Runs kubernetes/examples/secret in a throwaway cluster, made with kind (https://kind.sigs.k8s.io).
#
#   tests/test_kubernetes.sh
#
# With an image of the real server, made elsewhere as pp-test-server:base: PP_REAL_SERVER=1
set -euo pipefail
cd "$(dirname "$0")/.."
name="${PP_CLUSTER:-pennypusher-test}"
kind="${KIND:-kind}"
work=$(mktemp -d)
server=ghcr.io/loknuslabs/pennypusher-background-services
web=ghcr.io/loknuslabs/pennypusher-web-client
export KUBECONFIG="$work/config"
finish() {
    status=$?
    if [ $status -ne 0 ]; then
        kubectl -n pennypusher get pods,pvc || true
        kubectl -n pennypusher describe pods | tail -n 60 || true
        kubectl -n pennypusher logs deploy/pennypusher-server --all-containers --tail 40 || true
    fi
    "$kind" delete cluster --name "$name" >/dev/null 2>&1 || true
    rm -rf "$work"
}
trap finish EXIT

python3 -c "import sys; sys.path.insert(0, 'tests'); import test_scripts; test_scripts.build_images()"
"$kind" create cluster --name "$name" --wait 120s
# The versions in the example.
tag() { python3 -c "import re, sys; print(re.search(sys.argv[1] + r'\n\s+newTag: (\S+)', open('kubernetes/examples/secret/kustomization.yaml').read())[1])" "$1"; }
docker tag pp-test-server:base "$server:$(tag $server)"
docker tag pp-test-web "$web:$(tag $web)"
for image in "$server:$(tag $server)" "$web:$(tag $web)"; do "$kind" load docker-image "$image" --name "$name"; done

cp -R kubernetes "$work/"
secret="$work/kubernetes/examples/secret/secret.yaml"
sed -i.bak -E 's/^(  LOKSTEP_LICENSE_KEY:).*/\1 "00000000-0000-4000-8000-000000000001"/; s/^(  (DB_PASSWORD|SECRET_KEY|FERNET_KEY):).*/\1 "a-long-text-for-a-test-0123456789"/' "$secret"
kubectl apply -k "$work/kubernetes/examples/secret"
kubectl -n pennypusher rollout status statefulset/pennypusher-database --timeout 5m
kubectl -n pennypusher rollout status deployment/pennypusher-web --timeout 3m
kubectl -n pennypusher rollout status deployment/pennypusher-server --timeout 8m

kubectl -n pennypusher port-forward service/pennypusher 18099:80 >/dev/null &
forward=$!
for _ in $(seq 1 20); do curl -fs -o /dev/null http://localhost:18099/api/health/live && break; sleep 1; done
grep '"ready"' <<<"$(curl -fsS http://localhost:18099/api/health/ready)" >/dev/null
grep -i '<html\|<!doctype' <<<"$(curl -fsS http://localhost:18099/)" >/dev/null
# The files of the web client, and one of the server, are all at /static/.
files=$(curl -fsS http://localhost:18099/ | grep -oE '(src|href)="/static/[^"]+"' | cut -d'"' -f2)
[ -n "$files" ]
own=/static/stub.css; [ -z "${PP_REAL_SERVER:-}" ] || own=/static/admin/css/base.css
for file in $files $own; do
    type=$(curl -fsS -o /dev/null -w '%{content_type}' "http://localhost:18099$file")
    case "$type" in *html* | '') echo "$file is $type"; exit 1 ;; esac
done
grep '"version"' <<<"$(curl -fsS http://localhost:18099/ping/)" >/dev/null
kill $forward
exec_server() { kubectl -n pennypusher exec deploy/pennypusher-server -c api -- "$@"; }
[ -n "$(exec_server cat /data/setup-token)" ]
grep 'Backup written to /backups/' <<<"$(exec_server python manage.py backup)" >/dev/null

# The data is still there after the server was replaced.
machine=$(exec_server python manage.py machine_id | grep -Ex '[0-9a-f-]{36}')
kubectl -n pennypusher rollout restart deployment/pennypusher-server
kubectl -n pennypusher rollout status deployment/pennypusher-server --timeout 8m
[ "$machine" = "$(exec_server python manage.py machine_id | grep -Ex '[0-9a-f-]{36}')" ]
echo "✓ kubernetes"
