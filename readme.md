# taiga chart

Helm chart for [Taiga](https://taiga.io) (project management) on Kubernetes: the Taiga API, async worker, events,
front end, protected media and an nginx gateway, with migrations as a Helm hook. Optional:
[taiga-auth](https://github.com/ecclesias-de/taiga-auth) (SSO via OIDC, local logins with TOTP, access tokens, agents
for AI) and a NetworkPolicy for the Taiga API.

PostgreSQL and RabbitMQ are **not** part of the chart. Run them separately, e.g. with the Bitnami charts as in
[helmfile.yaml](helmfile.yaml).

```mermaid
flowchart LR
  user([Browser]) --> ingress[Ingress]
  ingress -- "/" --> gateway[gateway<br/>nginx]
  ingress -- "/events" --> events[events]
  gateway -- "/" --> front[front]
  gateway -- "/api/, /admin/" --> backend[backend<br/>Taiga API]
  gateway -- "/media/" --> protected[protected]
  gateway -. "/static/, /_protected/" .-> pvc[(PVC<br/>static, media)]
  backend --> pvc
  async[async<br/>celery] --> pvc
  backend --> db[(PostgreSQL)]
  async --> db
  backend -- async vhost --> mq[(RabbitMQ)]
  async --> mq
  backend -- events vhost --> mq
  events --> mq
```

## Quick start

```yaml
# values.yaml - the minimum
ingress:
  hostname: taiga.example.org
database:
  host: postgresql
  db: taiga
  user: taiga
  password: …
rabbitmq:
  events: {hostname: rabbitmq, username: taiga, password: …}
  async:  {hostname: rabbitmq, username: taiga, password: …}
secrets:
  TAIGA_SECRET_KEY: …            # long random string; also signs the media URLs
  DEFAULT_FROM_EMAIL: taiga@example.org
  EMAIL_HOST: smtp.example.org
  EMAIL_PORT: 587
  EMAIL_HOST_USER: …
  EMAIL_HOST_PASSWORD: …
persistence:
  storageClassName: …            # ReadWriteMany
```

```sh
helm install taiga charts/taiga -n taiga -f values.yaml     # first install: without --wait, see docs/operations.md
kubectl exec -it -n taiga deployment/backend-taiga -- python manage.py createsuperuser
helm upgrade --atomic --wait --timeout 10m taiga charts/taiga -n taiga -f values.yaml   # upgrades
```

RabbitMQ needs the vhosts `events` and `async`. The release name `taiga` gives the resource names `backend-taiga`,
`gateway-taiga` and so on. With any other name it is `<component>-<release>-taiga`.

## Documentation

| | |
|---|---|
| [docs/architecture.md](docs/architecture.md) | components, routing, storage, secrets, security contexts |
| [docs/configuration.md](docs/configuration.md) | all values, the Taiga settings from `secrets`, existing secrets |
| [docs/operations.md](docs/operations.md) | install, upgrades and migrations, admin, debugging, tests, chart releases |
| [docs/taiga-auth.md](docs/taiga-auth.md) | taiga-auth: images, values, checks, network policy, central Taiga MCP (taigactl) |
| [docs/known-issues.md](docs/known-issues.md) | known problems of the chart |

## Images

| component | default image |
|---|---|
| backend, async, migrate job | `taigaio/taiga-back` (taiga-auth: `ghcr.io/ecclesias-de/taiga-auth-back`) |
| front | `taigaio/taiga-front` (taiga-auth: `ghcr.io/ecclesias-de/taiga-auth-front`) |
| events | `taigaio/taiga-events` |
| protected | `registry.rz1.metaways.net/devops/taiga-protected` |
| gateway | `nginxinc/nginx-unprivileged` |

Events: the upstream image of Taiga 6.8 used a deprecated RabbitMQ library and did not work with the newest RabbitMQ.
Back then we ran our own image ([byteplow/taiga-events 6.8.0-mw1](https://github.com/byteplow/taiga-events/tree/6.8.0-mw1)).
Since Taiga 6.9 the default is the upstream image again.

##
<img src="https://erzbistum-hamburg.de/_layout/EBHH_Logo_hoch.png" alt="erzbistum-hamburg logo" width="200"/></br>
Mit freundlicher Unterstützung vom Erzbistum Hamburg
