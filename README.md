# VK Microservices - Kubernetes Manifests

Centralized Kubernetes manifests for the VK Microservices Platform.

## Structure

```
k8s-manifests/
├── base/                    # Shared resources
│   ├── namespace.yaml       # vk-platform namespace
│   ├── jwt-secret.yaml      # JWT secret for auth
│   └── ghcr-secret.yaml     # GitHub Container Registry secret
│
├── service-discovery/       # Eureka Server
│   ├── deployment.yaml
│   └── service.yaml
│
├── api-gateway/             # Spring Cloud Gateway
│   ├── deployment.yaml
│   └── service.yaml
│
├── auth-service/            # JWT Auth Service
│   ├── deployment.yaml
│   └── service.yaml
│
├── order-service/           # Order API Service
│   ├── deployment.yaml
│   └── service.yaml
│
└── kustomization.yaml       # Kustomize configuration
```

## Docker Images

Images are pulled from GitHub Container Registry:

| Service | Image |
|---------|-------|
| service-discovery | `ghcr.io/vkuppan/service-discovery:latest` |
| api-gateway | `ghcr.io/vkuppan/api-gateway:latest` |
| auth-service | `ghcr.io/vkuppan/auth-service:latest` |
| order-service | `ghcr.io/vkuppan/order-service:latest` |

## Prerequisites

- Kubernetes cluster (minikube, kind, EKS, GKE, AKS)
- kubectl configured
- GitHub Personal Access Token (PAT) with `read:packages` scope

## Setup GitHub Container Registry Secret

### Step 1: Create a GitHub PAT

1. Go to GitHub → Settings → Developer settings → Personal access tokens
2. Generate new token with `read:packages` scope
3. Copy the token

### Step 2: Create the Kubernetes Secret

```bash
# Option A: Using kubectl (Recommended)
kubectl create namespace vk-platform

kubectl create secret docker-registry ghcr-secret \
  --namespace=vk-platform \
  --docker-server=ghcr.io \
  --docker-username=YOUR_GITHUB_USERNAME \
  --docker-password=YOUR_GITHUB_PAT \
  --docker-email=YOUR_EMAIL

# Option B: Manual base64 encoding
# 1. Create docker config
echo -n '{"auths":{"ghcr.io":{"username":"YOUR_GITHUB_USERNAME","password":"YOUR_GITHUB_PAT"}}}' | base64

# 2. Replace REPLACE_WITH_BASE64_ENCODED_DOCKER_CONFIG in base/ghcr-secret.yaml
```

## Deployment

### Option 1: Deploy All at Once (Kustomize)

```bash
# First, create the ghcr-secret manually (see above)
# Then remove ghcr-secret.yaml from kustomization if created manually

kubectl apply -k .
```

### Option 2: Deploy Step by Step

```bash
# 1. Create namespace
kubectl apply -f base/namespace.yaml

# 2. Create secrets
kubectl create secret docker-registry ghcr-secret \
  --namespace=vk-platform \
  --docker-server=ghcr.io \
  --docker-username=YOUR_GITHUB_USERNAME \
  --docker-password=YOUR_GITHUB_PAT \
  --docker-email=YOUR_EMAIL

kubectl apply -f base/jwt-secret.yaml

# 3. Deploy Service Discovery first
kubectl apply -f service-discovery/

# 4. Wait for Eureka to be ready
kubectl wait --for=condition=ready pod -l app=service-discovery -n vk-platform --timeout=120s

# 5. Deploy other services
kubectl apply -f auth-service/
kubectl apply -f order-service/
kubectl apply -f api-gateway/
```

## Verify Deployment

```bash
# Check all pods
kubectl get pods -n vk-platform

# Check services
kubectl get svc -n vk-platform

# Check if images are being pulled
kubectl describe pod -l app=api-gateway -n vk-platform | grep -A5 "Events"

# Check logs
kubectl logs -l app=api-gateway -n vk-platform
```

## Access Services

```bash
# Port forward API Gateway
kubectl port-forward svc/api-gateway 9080:80 -n vk-platform

# Access Eureka Dashboard
kubectl port-forward svc/service-discovery 8761:8761 -n vk-platform
```

## Test the API

```bash
# 1. Get token
curl -X POST http://localhost:9080/auth/token \
  -H "Content-Type: application/json" \
  -d '{"username": "admin", "password": "admin123"}'

# 2. Get order (use token from step 1)
curl http://localhost:9080/order/getOrder \
  -H "Authorization: Bearer <your-token>"
```

## Service Ports

| Service | Container Port | K8s Service Port |
|---------|---------------|------------------|
| service-discovery | 8761 | 8761 |
| api-gateway | 9080 | 80 (LoadBalancer) |
| auth-service | 8081 | 8081 |
| order-service | 8082 | 8082 |

## Troubleshooting

### ImagePullBackOff Error

```bash
# Check the error
kubectl describe pod <pod-name> -n vk-platform

# Verify secret exists
kubectl get secret ghcr-secret -n vk-platform

# Test secret manually
kubectl run test --image=ghcr.io/vkuppan/service-discovery:latest \
  --overrides='{"spec":{"imagePullSecrets":[{"name":"ghcr-secret"}]}}' \
  -n vk-platform --rm -it --restart=Never -- echo "Image pulled successfully"
```

### Service Not Registering with Eureka

```bash
# Check Eureka logs
kubectl logs -l app=service-discovery -n vk-platform

# Check service logs
kubectl logs -l app=auth-service -n vk-platform
```

## Clean Up

```bash
kubectl delete -k .
# or
kubectl delete namespace vk-platform
```
# k8s-manifests
# k8s-manifests
