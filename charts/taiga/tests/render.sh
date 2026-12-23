#!/bin/sh
# Render tests of the taiga chart: helm lint, and the value checks of taiga-auth (templates/_taiga-auth.tpl,
# taigaAuth.checks) fail rendering with a clear message.
#
#   charts/taiga/tests/render.sh            (needs helm, or docker: runs alpine/helm)
set -u
chart=$(cd "$(dirname "$0")/.." && pwd)
if command -v helm > /dev/null 2>&1; then
    helm() { command helm "$@"; }
else
    host_chart=$chart
    helm() { docker run --rm -v "$host_chart:/chart:ro" -w /chart alpine/helm:3.16.4 "$@"; }
    chart=/chart
fi
failures=0
base="--set ingress.hostname=t.example.org --set taigaAuth.enabled=true --set taigaAuth.trustedProxies=10.244.0.0/16"
key="--set taigaAuth.secrets.TAIGA_AUTH_ENC_KEY=x"

ok() {  # ok <what> <args...>: renders
    what=$1; shift
    if out=$(helm template t "$chart" "$@" 2>&1); then echo "ok   $what"; else echo "FAIL $what"; echo "$out" | tail -3; failures=$((failures + 1)); fi
}
fails() {  # fails <what> <expected message> <args...>: rendering fails with the message
    what=$1; msg=$2; shift 2
    out=$(helm template t "$chart" "$@" 2>&1)
    if [ $? -ne 0 ] && echo "$out" | grep -qF -- "$msg"; then echo "ok   $what"; else echo "FAIL $what (expected: $msg)"; echo "$out" | tail -3; failures=$((failures + 1)); fi
}

if helm lint "$chart" --set ingress.hostname=t.example.org > /dev/null; then echo "ok   helm lint"; else echo "FAIL helm lint"; failures=$((failures + 1)); fi
ok "taiga-auth off" --set ingress.hostname=t.example.org
# shellcheck disable=SC2086
{
ok "taiga-auth with agents" $base $key --set taigaAuth.agents.enabled=true --set "taigaAuth.agents.networks=10.244.0.0/16\,fd00::/64"
ok "existingSecret (not checkable without a cluster)" $base --set taigaAuth.existingSecret=taiga-auth
ok "networkPolicy" $base $key --set networkPolicy.enabled=true
fails "agents without networks" "taigaAuth.agents.networks is required" $base $key --set taigaAuth.agents.enabled=true
fails "agents with a placeholder" "is not a network" $base $key --set taigaAuth.agents.enabled=true --set "taigaAuth.agents.networks=<network of the taiga-mcp>"
fails "agents with a host name" "is not a network" $base $key --set taigaAuth.agents.enabled=true --set taigaAuth.agents.networks=gateway.example.org
fails "trustedProxies invalid" "taigaAuth.trustedProxies" --set ingress.hostname=t.example.org --set taigaAuth.enabled=true $key --set "taigaAuth.trustedProxies=<pod CIDR>"
fails "trustedProxies missing" "taigaAuth.trustedProxies is required" --set ingress.hostname=t.example.org --set taigaAuth.enabled=true $key
fails "existingSecret and secrets" "existingSecret and secrets are both set" $base $key --set taigaAuth.existingSecret=taiga-auth
fails "no TAIGA_AUTH_ENC_KEY" "TAIGA_AUTH_ENC_KEY is required" $base
}
networkpolicy=$(helm template t "$chart" $base $key --set networkPolicy.enabled=true --show-only templates/networkpolicy.yaml 2>&1)
if [ "$(echo "$networkpolicy" | grep -c "app.kubernetes.io/name: taigactl")" = 2 ] \
    && echo "$networkpolicy" | grep -q "port: 8000" && echo "$networkpolicy" | grep -q "port: 80$"; then
    echo "ok   networkPolicy: backend (8000) and gateway (80), taigactl allowed"
else
    echo "FAIL networkPolicy"; failures=$((failures + 1))
fi
migrate=$(helm template t "$chart" $base $key --show-only templates/backend/hooks/migrate.yaml 2>&1)
if echo "$migrate" | grep -n "check --tag security\|manage.py migrate" | head -1 | grep -q "check"; then
    echo "ok   migrate job: checks before migrating"
else
    echo "FAIL migrate job: checks before migrating"; failures=$((failures + 1))
fi
cleanup=$(helm template t "$chart" $base $key --show-only templates/backend/taiga-auth-cleanup.yaml 2>&1)
if echo "$cleanup" | grep -q "kind: CronJob" && echo "$cleanup" | grep -q "authcore_cleanup" \
    && echo "$cleanup" | grep -q "name: t-taiga-auth$" \
    && ! echo "$cleanup" | grep -q "app.kubernetes.io/component: backend$"; then
    echo "ok   taiga-auth cleanup CronJob (taiga-auth secret, not selected by the backend service)"
else
    echo "FAIL taiga-auth cleanup CronJob"; echo "$cleanup" | tail -3; failures=$((failures + 1))
fi
if ! helm template t "$chart" $base $key --set taigaAuth.cleanup.enabled=false 2>&1 | grep -q "kind: CronJob" \
    && ! helm template t "$chart" --set ingress.hostname=t.example.org 2>&1 | grep -q "kind: CronJob"; then
    echo "ok   no cleanup CronJob without taiga-auth or with cleanup.enabled=false"
else
    echo "FAIL cleanup CronJob rendered although switched off"; failures=$((failures + 1))
fi
echo "$failures failed"
[ "$failures" = 0 ]
