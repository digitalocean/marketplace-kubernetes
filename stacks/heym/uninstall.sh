#!/bin/sh
set -eu

labels=$(kubectl get namespace heym -o jsonpath='{.metadata.labels.heym\.run/installer}:{.metadata.labels.pod-security\.kubernetes\.io/enforce}')
if [ "$labels" != digitalocean:restricted ]; then
  echo "Expected a dedicated, restricted Heym Marketplace namespace." >&2
  exit 1
fi

# Keep credentials and both claims so a reinstall can read the original data.
helm uninstall heym --namespace heym --cascade foreground --wait --timeout 5m --ignore-not-found
helm uninstall heym-postgres --namespace heym --cascade foreground --wait --timeout 5m --ignore-not-found
