# VK Microservices Platform - Kubernetes Manifests

This directory contains Kubernetes manifests for deploying the VK Microservices Platform using Kustomize.

## Directory Structure

```
k8s-manifests/
├── base/                           # Base configurations (shared across environments)
│   ├── kustomization.yaml          # Base kustomization file
│   ├── namespace.yaml              # Namespace definition
│   ├── jwt-secret.yaml             # JWT secret for authentication
│   ├── ghcr-secret.yaml            # GitHub Container Registry credentials
│   ├── auth-db-secret.yaml         # Auth database credentials
│   ├── order-db-secret.yaml        # Order database credentials
│   ├── database-config.yaml        # Database configuration (non-sensitive)
│   ├── mysql-config.yaml           # MySQL server configuration
│   └── services-config.yaml        # Service discovery configuration
│
├── databases/                      # Database deployments
│   ├── auth-db/
│   │   ├── pvc.yaml               # Persistent Volume Claim
│   │   ├── deployment.yaml        # MySQL deployment
│   │   └── service.yaml           # ClusterIP service
│   └── order-db/
│       ├── pvc.yaml
│       ├── deployment.yaml
│       └── service.yaml
│
├── service-discovery/              # Eureka service discovery
│   ├── deployment.yaml
│   └── service.yaml
│
├── api-gateway/                    # API Gateway
│   ├── deployment.yaml
│   └── service.yaml
│
├── auth-service/                   # Authentication service
│   ├── deployment.yaml
│   └── service.yaml
│
├── order-service/                  # Order management service
│   ├── deployment.yaml
│   └── service.yaml
│
├── overlays/                       # Environment-specific configurations
│   ├── local/                      # Local/Minikube environment
│   │   └── kustomization.yaml
│   ├── staging/                    # Staging environment
│   │   └── kustomization.yaml
│   └── production/                 # Production environment
│       └── kustomization.yaml
│
├── scripts/                        # Deployment and management scripts
│   ├── config.sh                   # Configuration variables
│   ├── deploy.sh                   # Deploy to any environment
│   ├── cleanup.sh                  # Remove all resources
│   ├── status.sh                   # Check deployment status
│   └── port-forward.sh             # Setup port forwarding
│
└── kustomization.yaml              # Root kustomization (references local overlay)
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

1. **Minikube** (for local development):
   ```bash
   # Install Minikube
   brew install minikube  # macOS

   # Start Minikube
   minikube start --memory=4096 --cpus=2

   # Enable required addons
   minikube addons enable storage-provisioner
   minikube addons enable metrics-server
   ```

2. **kubectl** installed and configured

3. **GitHub Container Registry Secret**:
   ```bash
   # Generate the secret value
   echo -n '{"auths":{"ghcr.io":{"username":"YOUR_GITHUB_USERNAME","password":"YOUR_GITHUB_PAT","auth":"BASE64_OF_USERNAME:PAT"}}}' | base64

   # Update base/ghcr-secret.yaml with the generated value
   ```

## Quick Start (Local/Minikube)

### Option 1: Using Scripts (Recommended)

```bash
# Make scripts executable
chmod +x scripts/*.sh

# Deploy to local environment
./scripts/deploy.sh local

# Check status
./scripts/status.sh

# Setup port forwarding (for debugging)
./scripts/port-forward.sh all

# Cleanup when done
./scripts/cleanup.sh local
```

### Option 2: Using kubectl directly

```bash
# Deploy using kustomize
kubectl apply -k overlays/local/

# Or from the root directory
kubectl apply -k .

# Check status
kubectl get all -n vk-platform

# Delete all resources
kubectl delete -k overlays/local/
```

## Accessing Services

### Minikube

After deployment, access services:

```bash
# Get Minikube IP
minikube ip

# API Gateway is exposed on NodePort 30080
# Access at: http://<minikube-ip>:30080

# Or use minikube service command
minikube service api-gateway -n vk-platform --url
```

### Port Forwarding (for debugging)

```bash
# Forward all services
./scripts/port-forward.sh all

# Or individual services
./scripts/port-forward.sh eureka         # http://localhost:8761
./scripts/port-forward.sh api-gateway    # http://localhost:9080
./scripts/port-forward.sh auth-db        # localhost:3306
./scripts/port-forward.sh order-db       # localhost:3307
```

## Environment-Specific Deployments

### Local (Minikube)
- Single replica for each service
- NodePort for API Gateway (port 30080)
- Standard StorageClass
- Debug logging enabled

```bash
kubectl apply -k overlays/local/
# or
./scripts/deploy.sh local
```

### Staging
- 2 replicas for each service
- LoadBalancer for API Gateway
- 5Gi storage for databases
- INFO logging

```bash
kubectl apply -k overlays/staging/
# or
./scripts/deploy.sh staging
```

### Production
- 3 replicas for each service
- Increased resource limits
- 20Gi/50Gi storage for databases
- WARN logging

```bash
kubectl apply -k overlays/production/
# or
./scripts/deploy.sh production  # Requires confirmation
```

## Configuration

### Modifying Secrets

**Important**: Update secrets before deploying to non-local environments!

1. Edit `base/auth-db-secret.yaml` and `base/order-db-secret.yaml`
2. Edit `base/jwt-secret.yaml`
3. Generate and update `base/ghcr-secret.yaml`

For production, consider using:
- Kubernetes External Secrets
- HashiCorp Vault
- AWS Secrets Manager / GCP Secret Manager
- Bitnami Sealed Secrets

### Modifying ConfigMaps

- `base/database-config.yaml` - Database names, hosts, connection pool settings
- `base/services-config.yaml` - Eureka URL, service endpoints
- `base/mysql-config.yaml` - MySQL server tuning parameters

### Environment Variables

Edit `scripts/config.sh` to customize:
- Namespace names
- Resource limits
- Timeouts
- Image registry and tags

## Architecture

```
                                    ┌─────────────────┐
                                    │   API Gateway   │
                                    │    (NodePort)   │
                                    │     :30080      │
                                    └────────┬────────┘
                                             │
                    ┌────────────────────────┼────────────────────────┐
                    │                        │                        │
           ┌────────▼────────┐      ┌────────▼────────┐      ┌────────▼────────┐
           │  Auth Service   │      │ Order Service   │      │     Eureka      │
           │     :8081       │      │     :8082       │      │     :8761       │
           └────────┬────────┘      └────────┬────────┘      └─────────────────┘
                    │                        │
           ┌────────▼────────┐      ┌────────▼────────┐
           │    Auth DB      │      │   Order DB      │
           │  (MySQL:3306)   │      │  (MySQL:3306)   │
           └─────────────────┘      └─────────────────┘
```

## Service Dependencies

Deployment order (handled by init containers):

1. **Databases** (auth-db, order-db) - Start first
2. **Service Discovery** (Eureka) - Start after databases
3. **Application Services** (auth-service, order-service) - Wait for DBs and Eureka
4. **API Gateway** - Start last, routes to all services

## Service Ports

| Service | Container Port | K8s Service Port | NodePort (Local) |
|---------|---------------|------------------|------------------|
| service-discovery | 8761 | 8761 | - |
| api-gateway | 9080 | 80 | 30080 |
| auth-service | 8081 | 8081 | - |
| order-service | 8082 | 8082 | - |
| auth-db | 3306 | 3306 | - |
| order-db | 3306 | 3306 | - |

## Health Checks

All services have:
- **Readiness Probe**: Checks if service is ready to receive traffic
- **Liveness Probe**: Checks if service is healthy (restarts if unhealthy)
- **Startup Probe**: Allows extra time for initial startup

Check health status:
```bash
./scripts/status.sh

# Or manually
kubectl get pods -n vk-platform
kubectl describe pod <pod-name> -n vk-platform
```

## Test the API

```bash
# 1. Get token
curl -X POST http://<minikube-ip>:30080/auth/token \
  -H "Content-Type: application/json" \
  -d '{"username": "admin", "password": "admin123"}'

# 2. Get order (use token from step 1)
curl http://<minikube-ip>:30080/order/getOrder \
  -H "Authorization: Bearer <your-token>"
```

## Troubleshooting

### Pods not starting

```bash
# Check pod status
kubectl get pods -n vk-platform

# Check pod events
kubectl describe pod <pod-name> -n vk-platform

# Check logs
kubectl logs <pod-name> -n vk-platform

# Check init container logs
kubectl logs <pod-name> -c wait-for-db -n vk-platform
```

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

### Database connection issues

```bash
# Check if database pods are running
kubectl get pods -l component=database -n vk-platform

# Check database logs
kubectl logs <auth-db-pod> -n vk-platform

# Test connectivity from a debug pod
kubectl run debug --rm -it --image=mysql:8.0 -n vk-platform -- \
  mysql -h auth-db -u auth_user -p
```

### Service discovery issues

```bash
# Port forward Eureka dashboard
kubectl port-forward svc/service-discovery 8761:8761 -n vk-platform

# Access http://localhost:8761 to see registered services

# Check service logs
kubectl logs -l app=auth-service -n vk-platform
```

### PVC issues on Minikube

```bash
# Check StorageClass
kubectl get sc

# Check PVCs
kubectl get pvc -n vk-platform

# Check PVs
kubectl get pv
```

## Cleanup

```bash
# Remove all resources but keep PVCs (preserve data)
./scripts/cleanup.sh local --keep-pvc

# Remove everything including data
./scripts/cleanup.sh local

# Remove entire namespace
./scripts/cleanup.sh local --all

# Or using kubectl
kubectl delete -k .
kubectl delete namespace vk-platform
```

## Production Considerations

Before deploying to production:

1. **Secrets**: Use external secrets management (Vault, AWS Secrets Manager)
2. **Storage**: Configure appropriate StorageClass (gp3, etc.)
3. **Replicas**: Ensure sufficient replicas for HA
4. **Resources**: Adjust CPU/memory limits based on load testing
5. **Network Policies**: Add network policies for security
6. **Monitoring**: Set up Prometheus/Grafana
7. **Logging**: Configure centralized logging (EFK/Loki)
8. **Backup**: Implement database backup strategy
9. **TLS**: Enable TLS for all services
10. **Image Tags**: Pin specific image versions (never use `latest`)

---

## Portable layout (DigitalOcean today, Google Cloud or anything else later)

```
base/ databases/ <service>/ frontend/   -> the apps, no provider specifics
components/                             -> optional building blocks
    lowmem          1 replica, small JVMs, small MySQL (testing footprint)
    public-lb       frontend gets a cloud LoadBalancer, gateway stays internal
    rabbitmq        broker + management UI + Prometheus metrics
    monitoring      Prometheus + Grafana (dashboard "VK Platform overview")
    logging         Elasticsearch + Kibana + Filebeat (3 day retention)
    pinpoint        Pinpoint APM server (experimental, ~2.5 GB RAM)
    pinpoint-agent  attaches the Pinpoint agent to the 4 services (experimental)
providers/doks | gke                    -> the ONLY provider specific part (LB annotations)
overlays/<name>                         -> picks resources + components + one provider
```

Why it moves easily: no manifest names a StorageClass (every provider uses its default),
there are no Helm charts, and the cloud-specific bits are two tiny files in `providers/`.

| Overlay | Contains | Nodes (2 vCPU / 4 GB) |
|---|---|---|
| `doks-minimal` | apps only | 1 |
| `doks` | apps + RabbitMQ + Prometheus/Grafana + Elasticsearch/Kibana | 2 |
| `doks-full` | `doks` + Pinpoint (experimental) | 3 |
| `gke` | same as `doks` on Google Kubernetes Engine (Standard) | 2 |

```bash
kubectl apply -k overlays/doks/          # deploy (or ./scripts/deploy.sh doks)
./scripts/tools.sh grafana               # open a tool UI through port-forward
```

To add another provider (AKS, EKS, ...): copy `providers/gke`, add its annotations if needed,
and copy `overlays/gke` pointing at it. Nothing else changes.
Tool credentials in the repo are testing values; replace them before real use.
