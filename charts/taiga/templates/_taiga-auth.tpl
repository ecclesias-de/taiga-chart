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
- name: TAIGA_AUTH_AGENT_TOKEN_MAX_DAYS
  value: {{ .Values.taigaAuth.agentTokenMaxDays | quote }}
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
