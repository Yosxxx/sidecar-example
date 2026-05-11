#!/bin/bash
set -e

# Ingress: reverse proxy on :8080 -> the app on localhost:80 (same pod).
# Egress: regular forward proxy on :8081, used by the app via HTTPS_PROXY.
# Both share /app/sidecar_addon.py for logging; LOG_DIRECTION distinguishes them.

LOG_DIRECTION=INBOUND  mitmdump \
  --mode reverse:http://127.0.0.1:80 \
  --listen-port 8080 \
  --set ssl_insecure=true \
  --set termlog_verbosity=warn \
  --set flow_detail=0 \
  -s /app/sidecar_addon.py &

LOG_DIRECTION=OUTBOUND mitmdump \
  --mode regular \
  --listen-port 8081 \
  --set ssl_insecure=true \
  --set termlog_verbosity=warn \
  --set flow_detail=0 \
  -s /app/sidecar_addon.py &

# Exit if either mitmdump dies.
wait -n
exit $?
