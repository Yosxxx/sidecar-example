# FastAPI + mitmproxy Sidecar (Kubernetes POC)

A FastAPI app deployed to Kubernetes with a **mitmproxy sidecar** that
intercepts and logs every inbound and outbound HTTP request/response to
its stdout (visible via `kubectl logs`).

## How it works

```
                              Pod (shared network namespace)
                          ┌────────────────────────────────────┐
                          │                                    │
  client ── Service:80 ──►│  sidecar :8080 ──► app :80         │
                          │   (reverse proxy, logs INBOUND)    │
                          │                                    │
                          │  app ──HTTPS_PROXY──► sidecar :8081 │──► api.open-meteo.com
                          │                  (logs OUTBOUND)   │
                          └────────────────────────────────────┘
```

- **Ingress**: the Kubernetes Service routes to the sidecar's port 8080
  (a `mitmdump` running in reverse-proxy mode), which forwards to the
  FastAPI app on `127.0.0.1:80`. Every inbound request/response is logged.
- **Egress**: the FastAPI container has `HTTP_PROXY`/`HTTPS_PROXY` set to
  `127.0.0.1:8081`, where a second `mitmdump` runs as a regular forward
  proxy. The app's call to the Open-Meteo API flows through it and is
  logged.
- Both `mitmdump` instances load `sidecar_addon.py`, which prints full
  method/URL/headers/body for each flow, tagged `[INBOUND]` or `[OUTBOUND]`.

### TLS note

Open-Meteo is HTTPS-only. For mitmproxy to decrypt the stream, the client
must either trust mitmproxy's CA or skip verification. This POC takes the
shortcut and sets `verify=False` in the FastAPI app's `httpx` client.
For a production-y setup you would instead mount mitmproxy's CA cert
(`~/.mitmproxy/mitmproxy-ca-cert.pem`) into the app container via a
shared volume and point `SSL_CERT_FILE` at it.

## Prerequisites

- Docker Desktop with Kubernetes enabled
- `kubectl` configured against the Docker Desktop context

No external container registry is required — Docker Desktop's Kubernetes
shares its image cache with the local Docker daemon, so locally built
images are pulled with `imagePullPolicy: IfNotPresent`.

## Project layout

```
.
├── main.py                  # FastAPI app (/, /items/, /weather)
├── sidecar_addon.py         # mitmproxy addon: logs req/resp to stdout
├── sidecar_entrypoint.sh    # runs both mitmdump instances
├── Dockerfile.fastapi
├── Dockerfile.sidecar
├── fastapi-deployment.yaml
└── README.md
```

## Build the images

```bash
docker build -t fastapi-app:latest -f Dockerfile.fastapi .
docker build -t log-sidecar:latest -f Dockerfile.sidecar .
```

## Deploy

```bash
kubectl apply -f fastapi-deployment.yaml
kubectl rollout status deploy/fastapi-app
```

## Try it

In one terminal, port-forward the Service:

```bash
kubectl port-forward service/fastapi-app 8080:80
```

In another, hit the endpoints:

```bash
# Inbound only
curl http://localhost:8080/
curl -X POST http://localhost:8080/items/ \
  -H 'content-type: application/json' \
  -d '{"name":"widget","qty":3}'

# Inbound + outbound (calls Open-Meteo via the sidecar's forward proxy)
curl 'http://localhost:8080/weather?latitude=-6.2&longitude=106.8'
```

## View the intercepted traffic

```bash
POD=$(kubectl get pod -l app=fastapi-app -o jsonpath='{.items[0].metadata.name}')
kubectl logs -f "$POD" -c sidecar-container
```

You'll see entries like:

```
===== [INBOUND] REQUEST =====
GET http://.../weather?latitude=-6.2&longitude=106.8
  host: ...
--- body ---
================================

===== [OUTBOUND] REQUEST =====
GET https://api.open-meteo.com/v1/forecast?latitude=-6.2&...
  host: api.open-meteo.com
--- body ---
================================

===== [OUTBOUND] RESPONSE =====
GET https://api.open-meteo.com/v1/forecast?... -> 200
  content-type: application/json
--- body ---
{"latitude":-6.2,"longitude":106.8,"current":{...}}
=================================

===== [INBOUND] RESPONSE =====
GET http://.../weather?... -> 200
--- body ---
{"upstream_status":200,"upstream_body":{...}}
================================
```

## Cleanup

```bash
kubectl delete -f fastapi-deployment.yaml
```
