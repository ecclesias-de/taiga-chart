# Architecture

## Components

Every component is a Deployment with a ClusterIP Service of the same name (`<component>-<basename>`). The basename is
the release name if it ends in `taiga`, else `<release>-taiga`.

| component | image | port | what it does |
|---|---|---|---|
| `backend` | `backend.deployment.image` | 8000 | Taiga API (gunicorn, 1 worker per pod, `--max-requests 500`). Runs `manage.py loaddata initial_project_templates` at every start. Probes: `GET /api/v1/stats/discover`. |
| `async` | the backend image | – | celery worker with beat (`-B`, concurrency 1, `--max-tasks-per-child 10`): mails, imports, exports, timed jobs. |
| `events` | `events.deployment.image` | 8888 (health 3023) | websockets for live updates in the browser. Reads `TAIGA_SECRET_KEY` and `EVENTS_PUSH_BACKEND_URL` (as `RABBITMQ_URL`) from the main secret. |
| `front` | `front.deployment.image` | 80 | the Angular front end (nginx). Probes: `GET /conf.json`. |
| `protected` | `protected.deployment.image` | 8003 | checks the signed media URLs (`TAIGA_SECRET_KEY`, max. age `ATTACHMENTS_MAX_AGE`) and lets the gateway serve the file through `/_protected/`. |
| `gateway` | `gateway.deployment.image` | 80 | nginx in front of everything (see below). Probes: `GET /conf.json` (passed to the front, so the gateway is ready only if a front pod is). |
| `auth-cleanup` CronJob | the backend image | – | only with taiga-auth: hourly `manage.py authcore_cleanup`, see [taiga-auth.md](taiga-auth.md#housekeeping). |
| migrate job | the backend image | – | Helm hook: `manage.py migrate` (with taiga-auth: system checks before and after). See [operations.md](operations.md#upgrades-and-migrations). |

The `async` replicas all run celery beat. With more than one replica, timed tasks may run more than once.

## Routing

Two Ingress objects for `ingress.hostname`, with the TLS secret `<hostname>-tls` (cert-manager via the
`kubernetes.io/tls-acme` annotation by default):

| Ingress | path | to |
|---|---|---|
| `<basename>` | `/` | gateway:80. With annotations set, it adds `nginx.ingress.kubernetes.io/proxy-body-size: 100m`. |
| `events-<basename>` | `/events` | events:8888. With annotations set, it adds the proxy timeouts of 7 days (websockets). |

The gateway (`templates/gateway/configmap.yaml`, `client_max_body_size 100M`):

| path | to |
|---|---|
| `/` | front |
| `/api/`, `/admin/` | backend:8000 |
| `/static/` | files from the PVC (`static`) |
| `/media/exports/` | files from the PVC (`media/exports`), without signature check |
| `/media/` | protected:8003, which answers with a redirect to the internal `/_protected/…` |
| `/_protected/` | internal only: files from the PVC (`media`), as attachment |

The gateway sets `X-Real-IP` and `X-Scheme` and passes the `X-Forwarded-For` of the caller on unchanged. It doesn't add
the caller (except on `/media/`). So the backend sees the gateway pod as client address and whatever `X-Forwarded-For`
the ingress controller (or any other caller of the gateway) sent. taiga-auth relies on that, see
[taiga-auth.md](taiga-auth.md#client-ip-and-network-policy).

## Storage

One PVC (`persistence`, `ReadWriteMany`, or `persistence.existingPvc`) with the subdirectories `static` and `media`:

| mounted by | |
|---|---|
| backend, async, migrate job (not the cleanup CronJob) | `/taiga-back/static`, `/taiga-back/media` (read and write) |
| gateway | `/taiga/static`, `/taiga/media` (serves the files) |

The pods run on different nodes, so the storage class must support `ReadWriteMany` (e.g. CephFS, NFS). The volume
belongs to the group 2000 (`fsGroup`). Backups: the database and the `media` directory.

## Configuration of the backend

`files/config.py` replaces the `settings/config.py` of the backend image (ConfigMap `backend-<basename>`, for the
migrate job a hook copy `backend-<basename>-migrate`). It reads the Taiga settings from environment variables. They
come from the main secret, see [configuration.md](configuration.md#taiga-settings-secrets). With
`TAIGA_AUTH_ENABLED=True` it appends the taiga-auth settings.

## Secrets

| secret | from | used by |
|---|---|---|
| `<basename>` (or `secrets.existingSecret`) | `secrets` plus generated keys (below) | backend, async, migrate job, cleanup CronJob, front: all keys as environment. events and protected: single keys. |
| `<basename>-auth` (or `taigaAuth.existingSecret`) | `taigaAuth.secrets` | backend, async, cleanup CronJob |
| `<basename>-auth-migrate` | `taigaAuth.secrets` (hook copy) | migrate job |

The chart adds these keys to the generated main secret:

| key | value |
|---|---|
| `CELERY_BROKER_URL` | `amqp://<user>:<password>@<host>:<port>/<vhost>` from `rabbitmq.async` |
| `EVENTS_PUSH_BACKEND_URL` | the same from `rabbitmq.events` |
| `POSTGRES_OPTIONS` | `-c search_path=public` |
| `TAIGA_SITES_DOMAIN` | `ingress.hostname` |

The database credentials are not part of the secret. They are environment variables of backend, async and the migrate
job (`database.*`, or `database.userSecret` / `database.connectionConfigMap`).

## Security contexts

| component | user | |
|---|---|---|
| backend, async, protected | 999:999 | non-root, `seccompProfile: RuntimeDefault`, no privilege escalation, all capabilities dropped |
| cleanup CronJob | 999:999 | like backend |
| migrate job | 999:999 | no privilege escalation (no seccomp profile, capabilities not dropped) |
| events | 99:99 | like backend |
| gateway | 101:101 | like backend (`nginx-unprivileged`) |
| front | as the image | no security context |

All pods have `fsGroup: 2000` (except the front) and use the service account `serviceAccount` (default: `default`).
