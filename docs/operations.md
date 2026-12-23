# Operations

## Requirements

* Kubernetes with an ingress controller (the annotations of the chart are for ingress-nginx) and, for TLS by
  annotation, cert-manager.
* A storage class with `ReadWriteMany`.
* PostgreSQL and RabbitMQ with the vhosts `events` and `async`, e.g. with the Bitnami charts as
  in [helmfile.yaml](../helmfile.yaml) (an example for a test cluster).

## Install

```sh
helm install taiga charts/taiga -n taiga --create-namespace -f values.yaml
kubectl rollout status -n taiga deployment/backend-taiga --timeout 10m
```

Order on the first install: Helm creates the PVC, secrets, deployments and services, then the migrate job runs
(`post-install` hook). Until it is done, the backend pods restart (the tables are missing), then they become ready.

**No `--wait` (and so no `--atomic`) on the first install:** Helm waits for the pods before it runs `post-install`
hooks, but the backend becomes ready only after the migration. With `--wait` the install times out (and `--atomic`
deletes it again). `helm upgrade --install` on a release that doesn't exist yet is an install too. Later upgrades take
`--atomic --wait` (below).

First admin:

```sh
kubectl exec -it -n taiga deployment/backend-taiga -- python manage.py createsuperuser
```

`/admin/` (Django admin) is behind the gateway. With taiga-auth, only from `taigaAuth.adminNetworks`.

## Upgrades and migrations

On upgrades the migrate job is a `pre-upgrade` hook: it runs **before** Helm updates the deployments, with the new
image, a hook copy of `config.py` and (taiga-auth) of the taiga-auth secret. The job and its hook resources are recreated
on every upgrade. The job is deleted when it succeeds.

With taiga-auth and `taigaAuth.checkOnMigrate` (default) the job runs `manage.py check --tag security --fail-level ERROR`
before and after `migrate`. An incomplete configuration (e.g. no `TAIGA_AUTH_ENC_KEY`) stops the upgrade before the
database changes.

A failed rollout after a successful migration leaves the old pods running on the new database. So upgrade atomically and
wait for the pods:

```sh
helm upgrade --atomic --wait --timeout 10m taiga charts/taiga -n taiga -f values.yaml
```

helmfile: `atomic: true` and `wait: true` on the release (or in `helmDefaults`). `--atomic` rolls back the Kubernetes
resources, not the database. Taiga migrations can't be undone automatically, so back up the database before an upgrade
of Taiga.

Upgrading Taiga: set the image tags (`backend`, `front`, maybe `events` and `protected`) together to the same Taiga
version. With taiga-auth the images come from taiga-auth (see [taiga-auth.md](taiga-auth.md#images)).

Without the hook (`backend.hooks.migrate.enabled: false`) run migrations yourself:
`kubectl exec deployment/backend-taiga -- python manage.py migrate`.

## Debugging

* Logs: `kubectl logs -n taiga deployment/backend-taiga` (gunicorn access log and errors), the same for `async`,
  `events`, `gateway`, `protected`.
* Migrate job: `kubectl logs -n taiga job/backend-taiga-migrate`. A failed job stays until the next upgrade.
* Diagnose mode: `debug.diagnoseMode.<component>.enabled: true` starts the container with `tail -f /dev/null`, without
  the service and without probes. Then e.g. `kubectl exec -it deployment/backend-taiga -- python manage.py shell`. For
  the migrate job: `backendmigrate`. Switch it off again afterwards. With `--atomic --wait` a backend in diagnose mode is
  ready at once.
* Mails without a mail server: `secrets.EMAIL_BACKEND: django.core.mail.backends.console.EmailBackend` writes them to the
  log of `async` and `backend`.

## Tests

```sh
charts/taiga/tests/render.sh
```

It runs `helm lint` and renders the chart with valid and invalid taiga-auth values: invalid values must fail with a
clear message, the network policy must cover backend and gateway, the migrate job must check before migrating. It needs
helm, or docker (it then runs `alpine/helm`).

## Chart releases

CI (`.gitlab-ci.yml`, component `gitlabci-components/helm-build`) packages the chart on merge requests, on the default
branch and on tags. Releases are git tags `taiga-chart-X.Y.Z`; `version` in `Chart.yaml` stays `0.0.0`, the component
sets the version when packaging. `appVersion` is the Taiga version for images without their own tag.
