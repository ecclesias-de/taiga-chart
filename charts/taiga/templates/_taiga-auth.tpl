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
