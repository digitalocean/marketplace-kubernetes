#!/bin/sh
set -eu

STACK=nightingale
NAMESPACE=nightingale
CHART_VERSION=9.4.0
CHART="https://github.com/flashcatcloud/n9e-helm/releases/download/helm-chart-$CHART_VERSION/nightingale-$CHART_VERSION.tgz"

# Chart 9.4.0 has no startup probe on the center. Restart it if the initial
# connection stalls while the database is still opening its volume.
probe='
  {print}
  /^          name: center$/ {
    print "          startupProbe:"
    print "            tcpSocket:"
    print "              port: 17000"
    print "            periodSeconds: 5"
    print "            failureThreshold: 24"
    matched++
  }
  END {if (matched != 1) exit 1}
'

if [ -z "${MP_KUBERNETES:-}" ]; then
  values="$(dirname "$0")/values.yml"
else
  values="https://raw.githubusercontent.com/digitalocean/marketplace-kubernetes/master/stacks/nightingale/values.yml"
fi

# StatefulSet volumes survive uninstall. Keep the same database credentials
# for upgrades and reinstalls while the original data volume is present.
if [ -z "$(kubectl get namespace "$NAMESPACE" --ignore-not-found -o name)" ]; then
  kubectl create namespace "$NAMESPACE"
fi
secret=nightingale-db-credentials
if [ -z "$(kubectl -n "$NAMESPACE" get secret "$secret" --ignore-not-found -o name)" ]; then
  openssl rand -hex 24 | tr -d '\n' | kubectl -n "$NAMESPACE" create secret generic "$secret" --from-file=password=/dev/stdin
fi
password=$(kubectl -n "$NAMESPACE" get secret "$secret" -o jsonpath='{.data.password}' | base64 -d)
[ "${#password}" -eq 48 ] || { echo "Invalid stored database credential" >&2; exit 1; }

printf 'database:\n  internal:\n    password: "%s"\n' "$password" |
  helm upgrade "$STACK" "$CHART" \
    --install --atomic --timeout 8m0s \
    --namespace "$NAMESPACE" \
    --values "$values" --values - \
    --post-renderer awk --post-renderer-args "$probe" \
    --version "$CHART_VERSION"
