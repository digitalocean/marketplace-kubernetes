#!/bin/sh
set -eu
umask 077

# Do not install a second copy or replace missing credentials on upgrade.
helm status heym -n heym >/dev/null
helm status heym-postgres -n heym >/dev/null
labels=$(kubectl get namespace heym -o jsonpath='{.metadata.labels.heym\.run/installer}:{.metadata.labels.pod-security\.kubernetes\.io/enforce}')
if [ "$labels" != digitalocean:restricted ]; then
  echo "Expected a dedicated, restricted Heym Marketplace namespace." >&2
  exit 1
fi
kubectl -n heym get secret heym-runtime heym-postgres-admin -o name >/dev/null

# The Marketplace runs each entry point on its own. Only fetch data files.
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
if [ -n "${MP_KUBERNETES:-}" ]; then
  base=https://raw.githubusercontent.com/digitalocean/marketplace-kubernetes/master/stacks/heym
  for file in values.yml postgres.yml kustomization.yaml; do
    curl -fsS "$base/$file" -o "$tmp/$file"
  done
else
  dir=$(dirname "$0")
  cp "$dir/values.yml" "$dir/postgres.yml" "$dir/kustomization.yaml" "$tmp/"
fi

# Resolve latest once per install or upgrade. A changed digest triggers a
# rollout, while a replacement pod keeps the release selected by Helm.
auth=$(curl -fsS --retry 3 'https://ghcr.io/token?service=ghcr.io&scope=repository:heymrun/heym:pull')
token=$(printf '%s\n' "$auth" | sed -n 's/.*"token"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p')
if [ -z "$token" ]; then
  echo "Could not obtain an anonymous GHCR pull token for Heym." >&2
  exit 1
fi
curl -fsSI --retry 3 -H "Authorization: Bearer $token" \
  -H 'Accept: application/vnd.oci.image.index.v1+json, application/vnd.docker.distribution.manifest.list.v2+json' \
  https://ghcr.io/v2/heymrun/heym/manifests/latest -o "$tmp/headers"
digest=$(awk 'tolower($1) == "docker-content-digest:" { sub(/\r$/, "", $2); print $2; exit }' "$tmp/headers")
if ! printf '%s\n' "$digest" | grep -Eq '^sha256:[0-9a-f]{64}$'; then
  echo "Could not resolve ghcr.io/heymrun/heym:latest to a SHA-256 digest." >&2
  exit 1
fi

# Cilium uses an entity for the API server. Other CNIs need its endpoint IPs.
resources=$(kubectl api-resources --api-group=cilium.io -o name)
if printf '%s\n' "$resources" | grep -q '^ciliumnetworkpolicies'; then
  set -- --set cni=cilium
else
  ips=$(kubectl -n default get endpoints kubernetes -o jsonpath='{.subsets[*].addresses[*].ip}')
  set --
  index=0
  for ip in $ips; do
    case "$ip" in *:*) mask=128 ;; *) mask=32 ;; esac
    set -- "$@" --set-string "networkPolicy.apiServerCIDRs[$index]=$ip/$mask"
    index=$((index + 1))
  done
  if [ "$index" = 0 ]; then
    echo "No Kubernetes API endpoints found." >&2
    exit 1
  fi
fi

cd "$tmp"
helm upgrade heym-postgres oci://registry-1.docker.io/cloudpirates/postgres \
  --namespace heym --version 0.24.1 -f postgres.yml --atomic --timeout 10m
helm upgrade heym oci://ghcr.io/amasolov/charts/heym \
  --namespace heym --version 0.5.0 -f values.yml --atomic --timeout 15m \
  --set-string "image.digest=$digest" \
  --hide-notes --post-renderer /bin/sh --post-renderer-args=-ec \
  --post-renderer-args='cat > heym.yaml; kubectl kustomize .' "$@"
