#!/usr/bin/env sh
set -eu

require_env() {
  var_name="$1"
  eval "val=\${$var_name:-}"
  if [ -z "$val" ]; then
    echo "[fatal] missing required env: $var_name" >&2
    exit 1
  fi
}

require_env UUID
require_env TUNNEL_TOKEN

: "${WS_PATH:=/vless}"
: "${XRAY_PORT:=10000}"
: "${TUNNEL_HOSTNAME:=}"
: "${CF_EDGE_PROTOCOL:=auto}"
: "${HEALTHCHECK_INTERVAL:=30}"

mkdir -p /etc/xray /etc/cloudflared /var/log

cat > /etc/xray/config.json <<JSON
{
  "log": {
    "loglevel": "warning"
  },
  "inbounds": [
    {
      "listen": "0.0.0.0",
      "port": ${XRAY_PORT},
      "protocol": "vless",
      "settings": {
        "decryption": "none",
        "clients": [
          {
            "id": "${UUID}",
            "level": 0,
            "email": "claw-cloud@local"
          }
        ]
      },
      "streamSettings": {
        "network": "ws",
        "security": "none",
        "wsSettings": {
          "path": "${WS_PATH}"
        }
      }
    }
  ],
  "outbounds": [
    {
      "protocol": "freedom"
    }
  ]
}
JSON

cat > /etc/cloudflared/config.yml <<YAML
ingress:
  - hostname: ${TUNNEL_HOSTNAME}
    service: http://127.0.0.1:${XRAY_PORT}
  - service: http_status:404
YAML

start_xray() {
  /usr/local/bin/xray -config /etc/xray/config.json >>/var/log/xray.log 2>&1 &
  XRAY_PID=$!
  echo "[info] xray started pid=${XRAY_PID}"
}

start_tunnel() {
  if [ "$CF_EDGE_PROTOCOL" = "auto" ]; then
    EDGE_ARGS=""
  else
    EDGE_ARGS="--protocol ${CF_EDGE_PROTOCOL}"
  fi
  # shellcheck disable=SC2086
  /usr/local/bin/cloudflared tunnel run --token "$TUNNEL_TOKEN" ${EDGE_ARGS} >>/var/log/cloudflared.log 2>&1 &
  TUNNEL_PID=$!
  echo "[info] cloudflared started pid=${TUNNEL_PID} protocol=${CF_EDGE_PROTOCOL}"
}

check_local_ws() {
  nc -z 127.0.0.1 "${XRAY_PORT}" >/dev/null 2>&1 || return 1
  return 0
}

cleanup() {
  kill "$XRAY_PID" "$TUNNEL_PID" >/dev/null 2>&1 || true
}

trap cleanup INT TERM

start_xray
start_tunnel

while true; do
  sleep "$HEALTHCHECK_INTERVAL"

  if ! kill -0 "$XRAY_PID" 2>/dev/null; then
    echo "[warn] xray crashed, restarting"
    start_xray
  fi

  if ! kill -0 "$TUNNEL_PID" 2>/dev/null; then
    echo "[warn] cloudflared crashed, restarting"
    start_tunnel
  fi

  if ! check_local_ws; then
    echo "[warn] local ws probe failed, restarting xray"
    kill "$XRAY_PID" >/dev/null 2>&1 || true
    start_xray
  fi
done
