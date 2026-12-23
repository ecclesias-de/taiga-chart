# Known issues

Problems of the chart as it is. Each one with the effect and what to do until it is fixed.

## Deployment

| issue | effect | until fixed |
|---|---|---|
| The migrate job is a `post-install` hook, and the backend becomes ready only after the migration. | `helm install --wait` (or `--atomic`, or `upgrade --install` of a new release) times out: Helm waits for the pods before it runs `post-install` hooks. | First install without `--wait`, see [operations.md](operations.md#install). |
| The migrate job takes `backend.deployment.image.pullPolicy`, the values have `imagePullPolicy`. | The job has no pull policy: Kubernetes defaults to `IfNotPresent` (`Always` for `latest`). A moving tag like `main` may run an old image in the job. | Use fixed tags. |
| The body size (100m) and the websocket timeouts (7 days) are added inside the `if` of `ingress.annotations`. | With empty `ingress.annotations` uploads are limited to the ingress-nginx default of 1m, and websockets close after 60 s. | Keep at least one annotation, or set them yourself. |
| No `ingressClassName`. | The default ingress class of the cluster applies. | Annotation `kubernetes.io/ingress.class` or a default class. |
| Every async replica runs celery beat (`-B`). | With more than one replica (default 2) timed tasks may run more than once. | `async.deployment.replicas: 1`, or accept it. |
| `metadata.team` and `metadata.name` have no default. | All resources get these labels with an empty value. | Set both. |
| `appVersion` (6.10.1) differs from the image tags in values.yaml (back 6.10.2, front 6.10.3). | Only matters for images without a tag (protected falls back to it if its tag is removed). | Set all tags. |

## Security

| issue | effect | until fixed |
|---|---|---|
| The front reads the whole main secret (`envFrom`). | `TAIGA_SECRET_KEY`, the mail password and the RabbitMQ URLs are environment variables of the front (nginx), which needs only three of the keys. | – |
| The gateway passes `X-Forwarded-For` on unchanged, and nothing restricts who reaches it by default. | With taiga-auth, a pod in the cluster can call the gateway with any `X-Forwarded-For` and count as coming from the breakglass, admin, token or agent networks. | `networkPolicy.enabled: true`, see [taiga-auth.md](taiga-auth.md#client-ip-and-network-policy). The NOTES warn only when agents are on. |
| RabbitMQ user and password go into the AMQP URLs without URL encoding. | Characters like `@ : / % #` in them break the URL. | Passwords without these characters, or `secrets.existingSecret` with encoded URLs. |
| The migrate job has no seccomp profile and doesn't drop capabilities. The front has no security context at all (runs as the image user, root for the master process). | Weaker than the other pods; may fail a restricted Pod Security Standard. | – |

## Code

| issue | |
|---|---|
| The helpers `<component>.secret` and `<component>.pvc` in `templates/*/_helper.tpl` refer to values that don't exist (`backend.secrets.existingSecret`, …). | Unused; they would fail if a template called them. |
| `protected.deployment.resources` is written twice in values.yaml. | The second one counts (the first is empty). |
| `Chart.yaml` has no `description`. | |
