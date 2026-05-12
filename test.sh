#!/bin/bash
set -e

NAMESPACE=default
PORT=8080

if [ -f .env ]; then
  echo "==> Loading environment variables from .env..."
  source .env
else
  echo "ERROR: .env file not found."
  exit 1
fi

# --- 1. Generate Deployment from Template ---
# This replaces ${DB_USER} etc. in the template with actual values
echo "==> Generating fastapi-deployment.yaml via envsubst..."
envsubst < fastapi-deployment.template.yaml > fastapi-deployment.yaml

# --- 2. Determine Zscaler Status ---
INSTALL_ZSCALER=false
if [ -f zscaler.crt ]; then
  echo "==> zscaler.crt detected. Building with certificate support..."
  INSTALL_ZSCALER=true
fi

# --- 3. Build images with ARG ---
echo "==> Building images..."
docker build -t fastapi-app:latest \
  --build-arg INSTALL_ZSCALER=$INSTALL_ZSCALER \
  -f Dockerfile.fastapi .

docker build -t log-sidecar:latest \
  --build-arg INSTALL_ZSCALER=$INSTALL_ZSCALER \
  -f Dockerfile.sidecar .

# --- 4. Loading images into cluster node ---
NODE=$(kubectl get nodes -o jsonpath='{.items[0].metadata.name}')
for img in fastapi-app:latest log-sidecar:latest; do
  docker exec "$NODE" crictl rmi "docker.io/library/$img" 2>/dev/null || true
  docker save "$img" | docker exec -i "$NODE" ctr -n k8s.io images import -
done

# --- 5. Deploy ConfigMap and Generated Deployment ---
echo "==> Deploying to Kubernetes..."
kubectl apply -f configmap.yaml
kubectl apply -f fastapi-deployment.yaml

kubectl rollout restart deployment/fastapi-app -n "$NAMESPACE"
kubectl rollout status deploy/fastapi-app -n "$NAMESPACE"

# --- 6. Port-forward and Test ---
echo "==> Port-forwarding service/fastapi-app :$PORT -> :80..."
pkill -f "kubectl port-forward service/fastapi-app" 2>/dev/null || true
kubectl port-forward service/fastapi-app "$PORT:80" -n "$NAMESPACE" &
PF_PID=$!
trap "kill $PF_PID 2>/dev/null" EXIT
sleep 3 

echo "==> Hitting /weather endpoint..."
curl -s "http://localhost:$PORT/weather?latitude=-6.2&longitude=106.8" | jq .

echo ""
echo "==> Sidecar logs (Ctrl+C to stop):"
POD=$(kubectl get pod -l app=fastapi-app -n "$NAMESPACE" -o jsonpath='{.items[0].metadata.name}')
kubectl logs -f "$POD" -c sidecar-container -n "$NAMESPACE"