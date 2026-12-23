#!/bin/sh

set -e

################################################################################
# repo
################################################################################
helm repo add olake https://datazip-inc.github.io/olake-helm
helm repo update > /dev/null

################################################################################
# chart
################################################################################
STACK="olake"
CHART="olake/olake"
CHART_VERSION="0.0.41"
NAMESPACE="olake"

if [ -z "${MP_KUBERNETES}" ]; then
    # use local version of values.yml
    ROOT_DIR=$(git rev-parse --show-toplevel)
    values="$ROOT_DIR/stacks/olake/values.yml"
else
    # use github hosted master version of values.yml
    values="https://raw.githubusercontent.com/digitalocean/marketplace-kubernetes/master/stacks/olake/values.yml"
fi

helm upgrade "$STACK" "$CHART" \
  --atomic \
  --timeout 8m0s \
  --namespace "$NAMESPACE" \
  --values "$values" \
  --version "$CHART_VERSION"

# restart the workers so stopped syncs resume
# https://olake.io/docs/install/kubernetes/#post-upgrade-resume-stopped-syncs
kubectl rollout restart -n "$NAMESPACE" deployment/olake-workers
