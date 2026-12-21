# Heym Core

[Heym Core](https://heym.run) is a free, self-hosted runtime for AI agents.
Connect models and tools, add human approval steps, and inspect individual runs.
Heym Core is [source-available under MIT with the Commons Clause](https://github.com/heymrun/heym/blob/main/COMMONS-CLAUSE.md).

This stack installs one Heym Core instance with Alexey Masolov's
[community Helm chart](https://github.com/amasolov/heym-helm) 0.5.0. It also
installs PostgreSQL 16 with pgvector using the
[CloudPirates PostgreSQL chart](https://github.com/CloudPirates-io/helm-charts/tree/main/charts/postgres) 0.24.1.

Each installation or explicit upgrade resolves `ghcr.io/heymrun/heym:latest`
to a digest and passes it to Helm. A new digest triggers a rollout. Pod
restarts keep the selected image until the next install or upgrade.
PostgreSQL and both Helm chart versions remain fixed. Check the running
service for the installed Heym version, as the chart metadata can differ.

## Before installing

Use Kubernetes 1.30 or later with an enforcing NetworkPolicy provider and a
default storage class for two 10 GiB ReadWriteOnce volumes. The cluster and
volumes incur infrastructure charges. This single-instance setup does not
provide database failover.

Use a dedicated `heym` namespace. The installer creates it with restricted
Pod Security and refuses to take over an unrelated namespace. The runtime
can create pods in that namespace, so keep unrelated workloads and secrets
out of it. Sandboxes run as separate pods without a service account token
or Docker socket. Verify network isolation and a per-pod PID limit on your
nodes before allowing untrusted workloads. See the
[upstream Kubernetes guide](https://github.com/heymrun/heym/tree/main/deploy/kubernetes).

## Create the first administrator

[Connect kubectl to your cluster](https://docs.digitalocean.com/products/kubernetes/how-to/connect-to-cluster/).
Both services are private. Public registration is disabled. Replace
`you@example.com` with your own email address. Run these commands once
as a cluster operator. The last command prompts for your password.

```sh
kubectl -n heym patch secret heym-runtime --type=merge \
  -p '{"stringData":{"HEYM_ADMIN_EMAILS":"you@example.com"}}'
kubectl -n heym rollout restart deployment/heym
kubectl -n heym rollout status deployment/heym
kubectl -n heym exec -it deployment/heym -c heym -- sh -ec \
  'cd /app/backend && exec .venv/bin/python -m app.bootstrap_admin "$HEYM_ADMIN_EMAILS"'
```

Forward the service to your machine, open <http://localhost:4017> and sign in.

```sh
kubectl -n heym port-forward service/heym 4017:4017
```

Connect a model provider of your choice. External providers may charge for use.
For shared access, configure HTTPS, the public URL and an ingress policy
for your controller. Keep PostgreSQL private.

## Lifecycle

From a local checkout, use Helm 3.16+, kubectl with Kustomize, curl and OpenSSL.
Run the scripts from the repository root with the intended cluster selected.

```sh
./stacks/heym/deploy.sh
kubectl -n heym get pods,svc,pvc
```

Back up the database, application files and the two Secrets
`heym-runtime` and `heym-postgres-admin` securely before upgrades. Losing
the encryption key can make stored credentials unreadable.
Run `./stacks/heym/upgrade.sh` to upgrade the two Helm releases.
Both scripts apply the same readiness patch to the community chart.
The readiness endpoint checks the database. Liveness stays independent.

Run `./stacks/heym/uninstall.sh` to remove both releases. The namespace,
two Secrets and both volumes remain for reinstallation. The volumes can
continue to incur charges until you remove them. Restore missing credentials
from backup before reinstalling over existing data.
