# taiga-auth

The chart can run the [taiga-auth](https://github.com/ecclesias-de/taiga-auth) plugins: login via OIDC IdPs
(`oidcmulti`), local logins with TOTP (`mfa`), access tokens and agents for AI (`agenttokens`). All settings:
[docs/operations.md of taiga-auth](https://github.com/ecclesias-de/taiga-auth/blob/main/docs/operations.md).

## Images

taiga-auth needs its own images for backend (also async and the migrate job) and front. Releases are tagged `X.Y.Z`
and never overwritten; `main` is the latest commit, for test clusters only.

```yaml
backend:
  deployment:
    image: {repository: ghcr.io/ecclesias-de/taiga-auth-back, tag: "1.6.0"}
front:
  deployment:
    image: {repository: ghcr.io/ecclesias-de/taiga-auth-front, tag: "1.6.0"}
```

With these images and `taigaAuth.enabled: false` Taiga runs with its own login, unchanged. That is the rollback: no
upgrade back to the upstream images is needed, the plugin tables stay.

## Values

| value | environment (backend, async, migrate) | default | meaning |
|---|---|---|---|
| `taigaAuth.enabled` | `TAIGA_AUTH_ENABLED` (also front) | `false` | |
| `taigaAuth.plugins` | `TAIGA_AUTH_PLUGINS` (also front) | `mfa,oidcmulti,agenttokens` | any subset |
| `taigaAuth.trustedProxies` | `TAIGA_AUTH_TRUSTED_PROXIES` | – **required** | pod CIDR of the gateway: only from there `X-Forwarded-For` counts |
| `taigaAuth.breakglassNetworks` | `TAIGA_AUTH_BREAKGLASS_NETWORKS` | – | breakglass logins only from here |
| `taigaAuth.adminNetworks` | `TAIGA_AUTH_ADMIN_NETWORKS` | breakglass networks | `/admin/` only from here |
| `taigaAuth.accessMinutes` / `refreshHours` | `TAIGA_AUTH_ACCESS_MINUTES` / `_REFRESH_HOURS` | `15` / `12` | JWT lifetimes |
| `taigaAuth.tokenMaxDays` | `TAIGA_AUTH_TOKEN_MAX_DAYS` | `90` | access tokens: maximum validity (old name: `agentTokenMaxDays`) |
| `taigaAuth.tokenNetworks` | `TAIGA_AUTH_TOKEN_NETWORKS` | – (everywhere) | tokens acting as the person only from here |
| `taigaAuth.agents.enabled` | `TAIGA_AUTH_AGENTS` | `false` | agents (twins) per person; afterwards run `manage.py agenttokens_sync` |
| `taigaAuth.agents.networks` | `TAIGA_AUTH_AGENT_NETWORKS` | – **required with agents** | agent requests only from here, see [below](#client-ip-and-network-policy) |
| `taigaAuth.agents.tokenMaxDays` | `TAIGA_AUTH_AGENT_TOKEN_MAX_DAYS` | `30` | tokens that may act as an agent |
| `taigaAuth.agents.staticTokens` | `TAIGA_AUTH_AGENT_STATIC_TOKENS` | `true` | `false`: agents only with exchanged IdP tokens |
| `taigaAuth.agents.maxTwins` | `TAIGA_AUTH_AGENT_MAX_TWINS` | `5` | agents per person |
| `taigaAuth.agents.mail` | `TAIGA_AUTH_AGENT_MAIL` | `off` | `off`, `owner`, `custom` |
| `taigaAuth.exchange.idps` / `audience` | `TAIGA_AUTH_EXCHANGE_IDPS` / `_AUDIENCE` | – | token exchange (RFC 8693); `audience` is required with `idps` |
| `taigaAuth.extraEnv` | any | `[]` | further `TAIGA_AUTH_*` variables (list of `name`/`value`) |
| `taigaAuth.checkOnMigrate` | – | `true` | `manage.py check --tag security` before and after the migration |
| `taigaAuth.cleanup.enabled` / `schedule` | – | `true` / `17 * * * *` | CronJob `manage.py authcore_cleanup`, see [below](#housekeeping) |
| `taigaAuth.cleanup.auditDays` | – | `0` | delete audit events older than this many days; `0` keeps them |
| `taigaAuth.cleanup.resources` | – | 50m CPU, 300 Mi | |
| `taigaAuth.existingSecret` **or** `taigaAuth.secrets` | `TAIGA_AUTH_ENC_KEY`, IdP client secrets | – **required** | never both |

The IdPs are not values: they live in the database (Django admin → *Identity providers*, or `manage.py authcore_seed`,
see [docs/sso.md of taiga-auth](https://github.com/ecclesias-de/taiga-auth/blob/main/docs/sso.md)). Their client secrets
go into the taiga-auth secret, under the name the IdP references in `client_secret_env` (e.g. `TINE_RP_SECRET`).

`TAIGA_AUTH_ENC_KEY`: Fernet keys, comma separated, the first is the current one. A new key:
`python -c "from cryptography.fernet import Fernet; print(Fernet.generate_key().decode())"`. Better as
`existingSecret` (e.g. from sops or an external secret operator) than in the values.

The taiga-auth secret goes only to backend, async, the cleanup CronJob and the migrate job, not to the front. The migrate job uses a hook
copy (`<basename>-auth-migrate`), as it runs before Helm updates the regular secret. With `existingSecret` it uses that
secret directly.

## Checks before anything happens

Rendering fails with a clear message on:

* networks that are not an IP address or CIDR, comma separated (also placeholders like `<network ...>` or host names),
* agents without `agents.networks`, exchange IdPs without `audience`,
* `existingSecret` together with `secrets`, no `TAIGA_AUTH_ENC_KEY`,
* against a cluster only (not with `helm template` or `--dry-run`): an `existingSecret` that doesn't exist or has no
  `TAIGA_AUTH_ENC_KEY`.

The migrate job then checks the configuration in Taiga before migrating (`checkOnMigrate`, see
[operations.md](operations.md#upgrades-and-migrations)), e.g. `authcore.E001` (a new token path in Taiga the plugins
don't cover). Warnings like `authcore.W011` (users without login policy) and `agenttokens.W002` (projects without agent
role) only show in its log.

## Client IP and network policy

taiga-auth decides by the client IP: lockout, breakglass, `/admin/`, token and agent networks, audit. The backend sees
the gateway pod as client address. As that is in `trustedProxies`, taiga-auth takes the rightmost entry of
`X-Forwarded-For` that is not in `trustedProxies`. If there is none, it takes the gateway pod IP.

The gateway passes the `X-Forwarded-For` of its caller on unchanged and adds nothing:

* **Through the ingress:** the ingress controller must overwrite `X-Forwarded-For` with the client IP. Then the client
  IP counts, never the pod network.
* **A pod calling the gateway service directly**, without `X-Forwarded-For`, counts with the gateway pod IP, i.e. as the
  pod network. With its own `X-Forwarded-For` it counts as any address it writes there.

So without a network policy every pod of the cluster can claim to come from the breakglass, admin, token or agent
networks. Agent networks are usually the pod network, so with agents it can use agent tokens directly. The network
policy closes that:

```yaml
networkPolicy:
  enabled: true
  ingressController:              # who forwards the public traffic
    namespaceSelector: {matchLabels: {kubernetes.io/metadata.name: ingress-nginx}}
    podSelector: {matchLabels: {app.kubernetes.io/name: ingress-nginx}}
  allowMcp: true                  # the central Taiga MCP (taigactl)
taigaAuth:
  agents:
    enabled: true
    networks: 10.244.0.0/16       # pod network
```

| value | default | |
|---|---|---|
| `networkPolicy.enabled` | `false` | NetworkPolicies for backend (port 8000) and gateway (port 80) |
| `networkPolicy.ingressController.namespaceSelector` / `podSelector` | ingress-nginx in the namespace `ingress-nginx` | the ingress controller; **check the labels in your cluster**, else the public access is blocked |
| `networkPolicy.allowMcp` | `true` | allow the pods of taigactl |
| `networkPolicy.mcp.podSelector` | `app.kubernetes.io/name: taigactl` | the label of the taigactl chart |
| `networkPolicy.mcp.namespaceSelector` | `{}` = the namespace of Taiga | taigactl in another namespace: its namespace labels |
| `networkPolicy.extraFrom` | `[]` | further `from` entries (NetworkPolicyPeer), e.g. monitoring |

Allowed then are only the pods of this release, the ingress controller, taigactl and `extraFrom`. front, events and
protected are not restricted (they make no auth decisions). The cluster's CNI must enforce NetworkPolicies.

The NOTES after an install warn when agents are on without network policy. Breakglass, admin and token networks need
the policy just as much.

## Central Taiga MCP (taigactl)

taigactl is the agent gateway: AI clients reach Taiga only through it, with the agent token of their twin. Its chart
lives in the taigactl repo (ai-tools/taiga-mcp). For this chart:

* taigactl calls Taiga inside the cluster through the gateway service: `TAIGA_API_URL=http://gateway-<basename>/api/v1`
  (release `taiga`: `http://gateway-taiga/api/v1`). Not through the public URL: that counts with the public IP of the
  cluster, not as the agent network.
* It sends no `X-Forwarded-For`, so its requests count with the gateway pod IP. `taigaAuth.agents.networks` must
  therefore contain the pod network of the gateway pods, not only the address of taigactl.
* With `networkPolicy.enabled` it is allowed by its label `app.kubernetes.io/name: taigactl`.

## Rollout

Switching taiga-auth on, or upgrading it, runs migrations of the plugins in the migrate job. After switching agents on:

```sh
kubectl exec -n taiga deployment/backend-taiga -- python manage.py agenttokens_sync
```

Upgrade with `--atomic --wait`, see [operations.md](operations.md#upgrades-and-migrations).

## Housekeeping

The CronJob `backend-<basename>-auth-cleanup` (backend image, settings and secrets like the backend, no volume) runs
`manage.py authcore_cleanup` hourly: it deletes OIDC login states older than a day (every unauthenticated
`oidc/<idp>/start` creates one), MFA failure counters older than two days that lock nothing, and expired refresh tokens
(Taiga's `flushexpiredtokens`). The audit log stays, unless `cleanup.auditDays` is set. Without the job these tables
only grow; logins are not affected.

Run it once by hand:

```sh
kubectl create job -n taiga --from=cronjob/backend-taiga-auth-cleanup auth-cleanup-manual
```
