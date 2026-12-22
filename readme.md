# taiga chart

## events image
We currently use a custom events image. As the original taiga events image uses a deprecated rabbitmq library. It dose not work with the newest rabbirtmq version.
Source of our image: https://github.com/byteplow/taiga-events/tree/6.8.0-mw1

## taiga-auth

The chart can run the [taiga-auth](https://github.com/ecclesias-de/taiga-auth) plugins (login via OIDC IdPs, local
logins with TOTP, access tokens and agents). They need the taiga-auth images:

```yaml
backend:
  deployment:
    image: {repository: ghcr.io/ecclesias-de/taiga-auth-back, tag: sha-<commit>}   # async and migrate use it too
front:
  deployment:
    image: {repository: ghcr.io/ecclesias-de/taiga-auth-front, tag: sha-<commit>}
```

### Values

| value | environment (backend, async, migrate) | default | meaning |
|---|---|---|---|
| `taigaAuth.enabled` | `TAIGA_AUTH_ENABLED` (also front) | `false` | `false` with the taiga-auth images = Taiga's own login (rollback) |
| `taigaAuth.plugins` | `TAIGA_AUTH_PLUGINS` (also front) | `mfa,oidcmulti,agenttokens` | any subset |
| `taigaAuth.trustedProxies` | `TAIGA_AUTH_TRUSTED_PROXIES` | – **required** | pod CIDR of the gateway: only from there `X-Forwarded-For` counts |
| `taigaAuth.breakglassNetworks` | `TAIGA_AUTH_BREAKGLASS_NETWORKS` | – | breakglass logins only from here |
| `taigaAuth.adminNetworks` | `TAIGA_AUTH_ADMIN_NETWORKS` | breakglass networks | `/admin/` only from here |
| `taigaAuth.accessMinutes` / `refreshHours` | `TAIGA_AUTH_ACCESS_MINUTES` / `_REFRESH_HOURS` | `15` / `12` | JWT lifetimes |
| `taigaAuth.tokenMaxDays` | `TAIGA_AUTH_TOKEN_MAX_DAYS` | `90` | access tokens: maximum validity |
| `taigaAuth.tokenNetworks` | `TAIGA_AUTH_TOKEN_NETWORKS` | – (everywhere) | tokens acting as the person only from here |
| `taigaAuth.agents.enabled` | `TAIGA_AUTH_AGENTS` | `false` | agents (twins) per person; then `manage.py agenttokens_sync` |
| `taigaAuth.agents.networks` | `TAIGA_AUTH_AGENT_NETWORKS` | – **required with agents** | agent requests only from here (the central Taiga MCP); see network policy |
| `taigaAuth.agents.tokenMaxDays` | `TAIGA_AUTH_AGENT_TOKEN_MAX_DAYS` | `30` | tokens that may act as an agent |
| `taigaAuth.agents.staticTokens` | `TAIGA_AUTH_AGENT_STATIC_TOKENS` | `true` | `false`: agents only with exchanged IdP tokens |
| `taigaAuth.agents.maxTwins` | `TAIGA_AUTH_AGENT_MAX_TWINS` | `5` | agents per person |
| `taigaAuth.agents.mail` | `TAIGA_AUTH_AGENT_MAIL` | `off` | `off`, `owner`, `custom` |
| `taigaAuth.exchange.idps` / `audience` | `TAIGA_AUTH_EXCHANGE_IDPS` / `_AUDIENCE` | – | token exchange (RFC 8693) |
| `taigaAuth.extraEnv` | any | `[]` | further `TAIGA_AUTH_*` variables |
| `taigaAuth.checkOnMigrate` | – | `true` | `manage.py check --tag security` before and after the migration |
| `taigaAuth.existingSecret` **or** `taigaAuth.secrets` | `TAIGA_AUTH_ENC_KEY`, IdP client secrets | – **required** | never both |
| `networkPolicy.*` | – | off | who reaches the Taiga API (backend, gateway), see below |

All variables: [docs/operations.md of taiga-auth](https://github.com/ecclesias-de/taiga-auth/blob/main/docs/operations.md).

### Checks before anything happens

Rendering fails with a clear message on: networks that are no IP address / CIDR (also placeholders like
`<network ...>`), agents without `agents.networks`, `existingSecret` together with `secrets`, no
`TAIGA_AUTH_ENC_KEY`, and - against a cluster, not with `helm template` / `--dry-run` - an `existingSecret` that
doesn't exist or has no `TAIGA_AUTH_ENC_KEY`. Tests: `charts/taiga/tests/render.sh`.

### Migration and rollout

The migrations run in a Helm hook job (`post-install,pre-upgrade`), before the deployments are updated. It checks the
configuration first (`check --tag security`, `checkOnMigrate`), so an incomplete configuration stops the upgrade before
the database changes. Still the migration and the rollout belong together - a failed rollout after a migration leaves
old pods on the new database. Upgrade atomically and wait for the pods:

```sh
helm upgrade --install --atomic --wait --timeout 10m taiga charts/taiga -f values.yaml
```

helmfile: `atomic: true` and `wait: true` on the release (or `helmDefaults`).

### Network policy (agents)

With agents, `taigaAuth.agents.networks` names where agent requests may come from. If that is the pod network, every
pod of the cluster could use agent tokens - unless only the central Taiga MCP reaches the Taiga API:

```yaml
networkPolicy:
  enabled: true
  ingressController:              # who forwards the public traffic
    namespaceSelector: {matchLabels: {kubernetes.io/metadata.name: ingress-nginx}}
    podSelector: {matchLabels: {app.kubernetes.io/name: ingress-nginx}}
  allowMcp: true                  # pods with app.kubernetes.io/name: taigactl (chart of the Taiga MCP)
taigaAuth:
  agents:
    enabled: true
    networks: 10.244.0.0/16       # pod network
```

Backend and gateway then take connections only from the pods of this release, the ingress controller and taigactl.
The gateway counts too: it passes the caller on in `X-Forwarded-For`, a pod reaching it would count as agent gateway.
Requests through the ingress count with the client IP of `X-Forwarded-For` (`trustedProxies`), not as pod network.
taigactl calls Taiga in the cluster (the gateway service, e.g. `http://gateway-taiga/api/v1` for the release `taiga`), not
through the public URL (that one counts with the public IP of the cluster).

## 
<img src="https://erzbistum-hamburg.de/_layout/EBHH_Logo_hoch.png" alt="erzbistum-hamburg logo" width="200"/></br>
Mit freundlicher Unterstützung vom Erzbistum Hamburg