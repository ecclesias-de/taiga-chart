{{/*
taiga-auth plugins (https://github.com/ecclesias-de/taiga-auth)
Needs the taiga-auth images for backend and front (values taigaAuth, backend/front.deployment.image).
*/}}

{{- define "taigaAuth.secret" -}}
{{- if .Values.taigaAuth.existingSecret -}}
{{ .Values.taigaAuth.existingSecret }}
{{- else -}}
{{ include "basename" . }}-auth
{{- end -}}
{{- end -}}

{{/*
Secret data (also used by the migrate hook secret)
*/}}
{{- define "taigaAuth.secretData" -}}
TAIGA_AUTH_ENC_KEY: {{ required "taigaAuth.secrets.TAIGA_AUTH_ENC_KEY is required" .Values.taigaAuth.secrets.TAIGA_AUTH_ENC_KEY | quote }}
{{- range $key, $value := .Values.taigaAuth.secrets }}
{{- if ne $key "TAIGA_AUTH_ENC_KEY" }}
{{ $key }}: {{ $value | quote }}
{{- end }}
{{- end }}
{{- end -}}

{{/*
Switches for the front: which front plugins are active
env: {{- include "taigaAuth.env.front" . | nindent 10 }}
*/}}
{{- define "taigaAuth.env.front" -}}
- name: TAIGA_AUTH_ENABLED
  value: {{ ternary "True" "False" (.Values.taigaAuth.enabled | default false) | quote }}
- name: TAIGA_AUTH_PLUGINS
  value: {{ .Values.taigaAuth.plugins | quote }}
{{- end -}}

{{/*
Settings for backend, async and the migrate job
env: {{- include "taigaAuth.env.back" . | nindent 10 }}
*/}}
{{- define "taigaAuth.env.back" -}}
{{ include "taigaAuth.env.front" . }}
{{- if .Values.taigaAuth.enabled }}
- name: TAIGA_AUTH_TRUSTED_PROXIES
  value: {{ required "taigaAuth.trustedProxies is required (pod CIDR of the gateway)" .Values.taigaAuth.trustedProxies | quote }}
- name: TAIGA_AUTH_BREAKGLASS_NETWORKS
  value: {{ .Values.taigaAuth.breakglassNetworks | default "" | quote }}
- name: TAIGA_AUTH_ADMIN_NETWORKS
  value: {{ .Values.taigaAuth.adminNetworks | default "" | quote }}
- name: TAIGA_AUTH_ACCESS_MINUTES
  value: {{ .Values.taigaAuth.accessMinutes | quote }}
- name: TAIGA_AUTH_REFRESH_HOURS
  value: {{ .Values.taigaAuth.refreshHours | quote }}
- name: TAIGA_AUTH_TOKEN_MAX_DAYS
  value: {{ .Values.taigaAuth.tokenMaxDays | default .Values.taigaAuth.agentTokenMaxDays | default 90 | quote }}
- name: TAIGA_AUTH_TOKEN_NETWORKS
  value: {{ .Values.taigaAuth.tokenNetworks | default "" | quote }}
{{- with .Values.taigaAuth.agents }}
- name: TAIGA_AUTH_AGENTS
  value: {{ ternary "True" "False" (.enabled | default false) | quote }}
{{- if .enabled }}
- name: TAIGA_AUTH_AGENT_NETWORKS
  value: {{ required "taigaAuth.agents.networks is required with agents (network of the agent gateway)" .networks | quote }}
{{- end }}
- name: TAIGA_AUTH_AGENT_TOKEN_MAX_DAYS
  value: {{ .tokenMaxDays | default 30 | quote }}
- name: TAIGA_AUTH_AGENT_STATIC_TOKENS
  value: {{ ternary "True" "False" (ne (toString .staticTokens) "false") | quote }}
- name: TAIGA_AUTH_AGENT_MAX_TWINS
  value: {{ .maxTwins | default 5 | quote }}
- name: TAIGA_AUTH_AGENT_MAIL
  value: {{ .mail | default "off" | quote }}
{{- end }}
{{- with .Values.taigaAuth.exchange }}
{{- if .idps }}
- name: TAIGA_AUTH_EXCHANGE_IDPS
  value: {{ .idps | quote }}
- name: TAIGA_AUTH_EXCHANGE_AUDIENCE
  value: {{ required "taigaAuth.exchange.audience is required with exchange.idps" .audience | quote }}
{{- end }}
{{- end }}
{{- with .Values.taigaAuth.extraEnv }}
{{ toYaml . }}
{{- end }}
{{- end }}
{{- end -}}

{{/*
Secrets (TAIGA_AUTH_ENC_KEY, IdP client secrets) for backend, async and the migrate job - not for the front
envFrom: {{- include "taigaAuth.envFrom.back" . | nindent 10 }}
*/}}
{{- define "taigaAuth.envFrom.back" -}}
{{- if .Values.taigaAuth.enabled }}
- secretRef:
    name: {{ include "taigaAuth.secret" . }}
{{- end }}
{{- end -}}

{{/*
The migrate job runs as pre-upgrade hook, before the regular secret is created/updated:
it uses its own hook secret (templates/backend/hooks/migrate-config.yaml)
*/}}
{{- define "taigaAuth.envFrom.migrate" -}}
{{- if .Values.taigaAuth.enabled }}
- secretRef:
    {{- if .Values.taigaAuth.existingSecret }}
    name: {{ .Values.taigaAuth.existingSecret }}
    {{- else }}
    name: {{ include "taigaAuth.secret" . }}-migrate
    {{- end }}
{{- end }}
{{- end -}}

{{/*
A comma separated list of networks (IPv4/IPv6 address or CIDR): fails rendering on anything else, e.g. a placeholder
{{ include "taigaAuth.networks" (list "taigaAuth.agents.networks" .Values.taigaAuth.agents.networks) }}
*/}}
{{- define "taigaAuth.networks" -}}
{{- $name := index . 0 -}}
{{- $value := toString (index . 1 | default "") -}}
{{- range $item := splitList "," $value }}
{{- $net := trim $item }}
{{- if not (regexMatch "^([0-9]{1,3}(\\.[0-9]{1,3}){3}(/[0-9]{1,2})?|[0-9a-fA-F]*:[0-9a-fA-F:.]*(/[0-9]{1,3})?)$" $net) }}
{{- fail (printf "%s: %q is not a network (IP address or CIDR, comma separated, e.g. 10.244.0.0/16)" $name $net) }}
{{- end }}
{{- end }}
{{- end -}}

{{/*
Checks of the taiga-auth values before anything is rendered (templates/taiga-auth-checks.yaml): the migrate hook must
not run with a configuration the deployments can't start with
*/}}
{{- define "taigaAuth.checks" -}}
{{- with .Values.taigaAuth }}
{{- if .enabled }}
{{- include "taigaAuth.networks" (list "taigaAuth.trustedProxies" (required "taigaAuth.trustedProxies is required (pod CIDR of the gateway)" .trustedProxies)) }}
{{- if .breakglassNetworks }}{{ include "taigaAuth.networks" (list "taigaAuth.breakglassNetworks" .breakglassNetworks) }}{{ end }}
{{- if .adminNetworks }}{{ include "taigaAuth.networks" (list "taigaAuth.adminNetworks" .adminNetworks) }}{{ end }}
{{- if .tokenNetworks }}{{ include "taigaAuth.networks" (list "taigaAuth.tokenNetworks" .tokenNetworks) }}{{ end }}
{{- if .agents.enabled }}
{{- include "taigaAuth.networks" (list "taigaAuth.agents.networks" (required "taigaAuth.agents.networks is required with agents (network of the agent gateway)" .agents.networks)) }}
{{- end }}
{{- if and .existingSecret .secrets }}
{{- fail "taigaAuth: existingSecret and secrets are both set - use one of them" }}
{{- end }}
{{- if .existingSecret }}
{{- /* lookup only works against a cluster (not in helm template / --dry-run): then the namespace is found */}}
{{- if lookup "v1" "Namespace" "" $.Release.Namespace }}
{{- $secret := lookup "v1" "Secret" $.Release.Namespace .existingSecret }}
{{- if not $secret }}
{{- fail (printf "taigaAuth.existingSecret: the secret %q does not exist in the namespace %q - create it first (the migrate hook would run, the pods would not start)" .existingSecret $.Release.Namespace) }}
{{- end }}
{{- if not (hasKey ($secret.data | default dict) "TAIGA_AUTH_ENC_KEY") }}
{{- fail (printf "taigaAuth.existingSecret: the secret %q has no TAIGA_AUTH_ENC_KEY" .existingSecret) }}
{{- end }}
{{- end }}
{{- else }}
{{- $_ := required "taigaAuth.secrets.TAIGA_AUTH_ENC_KEY is required (or taigaAuth.existingSecret)" (.secrets | default dict).TAIGA_AUTH_ENC_KEY }}
{{- end }}
{{- end }}
{{- end }}
{{- end -}}
