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

# Preserve the generated database password from the installed release.
helm upgrade "$STACK" "$CHART" \
  --atomic --timeout 8m0s \
  --namespace "$NAMESPACE" \
  --reuse-values --values "$values" \
  --post-renderer awk --post-renderer-args "$probe" \
  --version "$CHART_VERSION"
