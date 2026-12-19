{{- define "devsu-demo-java.name" -}}
{{- default .Chart.Name .Values.nameOverride | trunc 63 | trimSuffix "-" }}
{{- end }}

{{- define "devsu-demo-java.fullname" -}}
{{- if .Values.fullnameOverride }}
{{- .Values.fullnameOverride | trunc 63 | trimSuffix "-" }}
{{- else }}
{{- $name := default .Chart.Name .Values.nameOverride }}
{{- if contains $name .Release.Name }}
{{- .Release.Name | trunc 63 | trimSuffix "-" }}
{{- else }}
{{- printf "%s-%s" .Release.Name $name | trunc 63 | trimSuffix "-" }}
{{- end }}
{{- end }}
{{- end }}

{{- define "devsu-demo-java.chart" -}}
{{- printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" | trunc 63 | trimSuffix "-" }}
{{- end }}

{{- define "devsu-demo-java.labels" -}}
helm.sh/chart: {{ include "devsu-demo-java.chart" . }}
{{ include "devsu-demo-java.selectorLabels" . }}
{{- if .Chart.AppVersion }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
{{- end }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
{{- end }}

{{- define "devsu-demo-java.selectorLabels" -}}
app.kubernetes.io/name: {{ include "devsu-demo-java.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end }}

{{- define "devsu-demo-java.serviceAccountName" -}}
{{- if .Values.serviceAccount.create }}
{{- default (include "devsu-demo-java.fullname" .) .Values.serviceAccount.name }}
{{- else }}
{{- default "default" .Values.serviceAccount.name }}
{{- end }}
{{- end }}

{{- define "devsu-demo-java.secretName" -}}
{{- if .Values.secrets.existingSecret }}
{{- .Values.secrets.existingSecret }}
{{- else }}
{{- printf "%s-secret" (include "devsu-demo-java.fullname" .) }}
{{- end }}
{{- end }}

{{- define "devsu-demo-java.dbUrl" -}}
{{- if .Values.config.externalDbUrl }}
{{- .Values.config.externalDbUrl }}
{{- else if .Values.postgresql.enabled }}
{{- printf "jdbc:postgresql://%s-postgresql:%d/%s" (include "devsu-demo-java.fullname" .) (int .Values.postgresql.port) .Values.secrets.dbName }}
{{- else }}
{{- "jdbc:h2:file:/app/data/test" }}
{{- end }}
{{- end }}
