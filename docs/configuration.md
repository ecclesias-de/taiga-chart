# Configuration

All values of [charts/taiga/values.yaml](../charts/taiga/values.yaml). **required** = the chart renders without it,
but Taiga doesn't work.

## Components

Per component (`backend`, `async`, `events`, `front`, `protected`, `gateway`):

| value | default | |
|---|---|---|
| `<component>.deployment.replicas` | backend 4, all others 2 | |
| `<component>.deployment.resources` | see values.yaml | requests and limits (memory limit = request, no CPU limit) |
| `<component>.deployment.image.repository` / `tag` / `imagePullPolicy` | see [readme](../readme.md#images) | not for `async`: it runs the backend image |
| `backend.hooks.migrate.enabled` | `true` | the migrate job (Helm hook) |
| `backend.hooks.migrate.resources` | 1 CPU, 1 Gi | |

Without `tag`, backend, front and protected use the `appVersion` of the chart. events and gateway need a tag.

| value | default | |
|---|---|---|
| `serviceAccount` | `default` | service account of all pods |
| `jobAnnotations` | – | annotations of the migrate job pod (e.g. to switch off a service mesh sidecar, which would keep the job running) |
| `metadata.team`, `metadata.name` | – | the labels `app.metaways.net/team` and `app.metaways.net/name` on all resources |

## Ingress

| value | default | |
|---|---|---|
| `ingress.enabled` | `true` | the Ingress objects for `/` and `/events` |
| `ingress.hostname` | – **required** | host of Taiga. Also `TAIGA_SITES_DOMAIN` of backend and front, and the TLS secret `<hostname>-tls`. |
| `ingress.annotations` | `kubernetes.io/tls-acme: "true"` | annotations of both Ingress objects. The chart adds the nginx body size (100m) and the websocket timeouts only when this isn't empty. |

There is no `ingressClassName`: the default ingress class of the cluster applies (or set it with an annotation).

## Database

PostgreSQL, not part of the chart.

| value | default | |
|---|---|---|
| `database.host` | – **required** | `POSTGRES_HOST` |
| `database.db` | – **required** | `POSTGRES_DB` |
| `database.user`, `database.password` | – **required** | `POSTGRES_USER`, `POSTGRES_PASSWORD` (plain environment variables in the pods) |
| `database.userSecret` | – | instead of user and password: an existing secret with the keys `username` and `password` |
| `database.connectionConfigMap` | – | instead of host: an existing ConfigMap with the key `HOST` |
| `database.sslmode` | `require` | `POSTGRES_SSLMODE` (libpq: `disable`, `require`, `verify-full`, …) |

The port is 5432. Another port: `POSTGRES_PORT` in `secrets`.

## RabbitMQ

Not part of the chart. Two vhosts, `events` (live updates) and `async` (celery).

| value | default | |
|---|---|---|
| `rabbitmq.events.hostname` / `username` / `password` | – **required** | |
| `rabbitmq.events.port` / `vhost` | `5672` / `events` | |
| `rabbitmq.async.*` | the same, vhost `async` | |

The chart puts the values together as `amqp://user:password@host:port/vhost` into the main secret (`EVENTS_PUSH_BACKEND_URL`,
`CELERY_BROKER_URL`), without URL encoding: user and password must not contain `@ : / % #`. With
`secrets.existingSecret` these values are not used (see below).

## Persistence

| value | default | |
|---|---|---|
| `persistence.accessMode` | `ReadWriteMany` | |
| `persistence.resources.requests.storage` | `2Gi` | |
| `persistence.storageClassName` | – (cluster default) | must support the access mode |
| `persistence.existingPvc` | – | use this PVC, create none |

## Taiga settings (`secrets`)

Every key of `secrets` becomes an environment variable of backend, async, migrate job and front (they all read the
whole secret). `files/config.py` turns them into Taiga settings. Values are strings; booleans are `true`/`false`.

| key | default in values.yaml | |
|---|---|---|
| `existingSecret` | – | use this secret instead, see below |
| `TAIGA_SECRET_KEY` | – **required** | Django secret key; also signs media URLs (protected) and the events tokens |
| `TAIGA_SITES_SCHEME` | `https` | |
| `WEBSOCKETS_SCHEME` | `wss` | |
| `EMAIL_BACKEND` | SMTP | `django.core.mail.backends.console.EmailBackend` writes mails to the log |
| `DEFAULT_FROM_EMAIL` | – **required** | |
| `EMAIL_HOST`, `EMAIL_PORT`, `EMAIL_HOST_USER`, `EMAIL_HOST_PASSWORD` | – **required** | |
| `EMAIL_USE_TLS` / `EMAIL_USE_SSL` | `true` / `false` | STARTTLS / SMTPS |
| `ENABLE_TELEMETRY` | `false` | |
| `ATTACHMENTS_MAX_AGE` | `360` | seconds a signed media URL is valid (protected); **required** in the secret |
| `MAX_PUBLIC_PROJECTS_PER_USER` | `0` | `0`: nobody creates public projects; any non-number (e.g. `none`): no limit. Can be overridden per user in `/admin/`. |

Further keys that `files/config.py` reads (not in values.yaml):

| key | default | |
|---|---|---|
| `MAX_PRIVATE_PROJECTS_PER_USER` | no limit | like `MAX_PUBLIC_PROJECTS_PER_USER` |
| `PUBLIC_REGISTER_ENABLED` | `false` | self-registration |
| `USER_EMAIL_ALLOWED_DOMAINS` | – | registration only with these mail domains (space separated) |
| `LANGUAGE_CODE` | `en-us` | default language |
| `DEFAULT_PROJECT_SLUG_PREFIX` | `false` | `true`: project slugs start with the username |
| `TAIGA_SUBPATH` | – | Taiga below a path (the gateway and ingress of the chart don't support it) |
| `WEBHOOKS_ENABLED` | `true` | |
| `WEBHOOKS_ALLOW_PRIVATE_ADDRESS` / `WEBHOOKS_ALLOW_REDIRECTS` | `false` | |
| `SESSION_COOKIE_SECURE`, `CSRF_COOKIE_SECURE` | `true` | |
| `CELERY_TIMEZONE` | `Europe/Madrid` | |
| `DEBUG` | `false` | never in production |
| `POSTGRES_PORT` | `5432` | |
| `POSTGRES_DISABLE_SERVER_SIDE_CURSORS` | `false` | `true` behind PgBouncer in transaction mode |
| `ENABLE_SLACK` | `false` | the Slack plugin (only if the image contains it) |
| `ENABLE_GITHUB_AUTH` + `GITHUB_API_CLIENT_ID` / `_SECRET` | `false` | only with `PUBLIC_REGISTER_ENABLED` |
| `ENABLE_GITLAB_AUTH` + `GITLAB_API_CLIENT_ID` / `_SECRET`, `GITLAB_URL` | `false` | only with `PUBLIC_REGISTER_ENABLED` |
| `ENABLE_GITHUB_IMPORTER` + `GITHUB_IMPORTER_CLIENT_ID` / `_SECRET` | `false` | |
| `ENABLE_JIRA_IMPORTER` + `JIRA_IMPORTER_CONSUMER_KEY`, `_CERT`, `_PUB_CERT` | `false` | |
| `ENABLE_TRELLO_IMPORTER` + `TRELLO_IMPORTER_API_KEY`, `_SECRET_KEY` | `false` | |

The front reads `TAIGA_SITES_SCHEME`, `TAIGA_SITES_DOMAIN` and `WEBSOCKETS_SCHEME` and builds `TAIGA_URL` and
`TAIGA_WEBSOCKETS_URL` from them.

### Existing secret

With `secrets.existingSecret: <name>` the chart creates no main secret and ignores the other keys of `secrets` and all
of `rabbitmq`. The secret must then contain everything the generated one would:

* the Taiga settings above, at least `TAIGA_SECRET_KEY`, `TAIGA_SITES_SCHEME`, `WEBSOCKETS_SCHEME`, `ATTACHMENTS_MAX_AGE` and the mail settings,
* `TAIGA_SITES_DOMAIN` (the host name),
* `CELERY_BROKER_URL` and `EVENTS_PUSH_BACKEND_URL` (`amqp://user:password@host:5672/vhost`),
* `POSTGRES_OPTIONS: -c search_path=public`.

## taiga-auth and network policy

`taigaAuth.*` and `networkPolicy.*`: see [taiga-auth.md](taiga-auth.md).

## Debugging

`debug.diagnoseMode.<component>.enabled: true` (`async`, `backend`, `backendmigrate`, `front`, `events`, `protected`,
`gateway`) starts the container with `debug.diagnoseMode.<component>.command` (default `tail -f /dev/null`) instead of
the service and switches off its probes. Then `kubectl exec` into the pod. See [operations.md](operations.md#debugging).
