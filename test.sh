#!/bin/bash
set -e

NAMESPACE=default
PORT=8080

echo "==> Building images..."
docker build -t fastapi-app:latest -f Dockerfile.fastapi .
docker build -t log-sidecar:latest -f Dockerfile.sidecar .

echo "==> Loading images into cluster node..."
NODE=$(kubectl get nodes -o jsonpath='{.items[0].metadata.name}')
for img in fastapi-app:latest log-sidecar:latest; do
  docker exec "$NODE" crictl rmi "docker.io/library/$img" 2>/dev/null || true
  docker save "$img" | docker exec -i "$NODE" ctr -n k8s.io images import -
done

echo "==> Deploying..."
kubectl apply -f fastapi-deployment.yaml
kubectl rollout restart deployment/fastapi-app -n "$NAMESPACE"
kubectl rollout status deploy/fastapi-app -n "$NAMESPACE"

echo "==> Port-forwarding service/fastapi-app :$PORT -> :80 (background)..."
pkill -f "kubectl port-forward service/fastapi-app" 2>/dev/null || true
kubectl port-forward service/fastapi-app "$PORT:80" -n "$NAMESPACE" &
PF_PID=$!
trap "kill $PF_PID 2>/dev/null" EXIT
sleep 2  # give port-forward time to establish

echo "==> Hitting /weather endpoint..."
curl -s "http://localhost:$PORT/weather?latitude=-6.2&longitude=106.8" | jq .

echo ""
echo "==> Sidecar logs (Ctrl+C to stop):"
POD=$(kubectl get pod -l app=fastapi-app -n "$NAMESPACE" -o jsonpath='{.items[0].metadata.name}')
kubectl logs -f "$POD" -c sidecar-container -n "$NAMESPACE"
