# Kubernetes Microservices Platform - Complete Learning Guide

This document explains every component in this Kubernetes deployment, what it does, and how everything connects together.

---

## Table of Contents

1. [Architecture Overview](#1-architecture-overview)
2. [Directory Structure Explained](#2-directory-structure-explained)
3. [Core Kubernetes Concepts](#3-core-kubernetes-concepts)
4. [Base Resources Explained](#4-base-resources-explained)
5. [Database Components](#5-database-components)
6. [Application Services](#6-application-services)
7. [Kustomize Overlays](#7-kustomize-overlays)
8. [Deployment Scripts](#8-deployment-scripts)
9. [How Services Connect](#9-how-services-connect)
10. [Troubleshooting Guide](#10-troubleshooting-guide)

---

## 1. Architecture Overview

```
┌─────────────────────────────────────────────────────────────────────────────┐
│                              KUBERNETES CLUSTER                              │
│                                                                              │
│  ┌─────────────────────────────────────────────────────────────────────────┐│
│  │                         NAMESPACE: vk-platform                          ││
│  │                                                                          ││
│  │   ┌──────────────┐                                                       ││
│  │   │   SECRETS    │  jwt-secret, auth-db-secret, order-db-secret         ││
│  │   └──────────────┘                                                       ││
│  │   ┌──────────────┐                                                       ││
│  │   │  CONFIGMAPS  │  database-config, mysql-config, services-config      ││
│  │   └──────────────┘                                                       ││
│  │                                                                          ││
│  │   ┌────────────────────────────────────────────────────────────────┐    ││
│  │   │                      DATA TIER (Databases)                      │    ││
│  │   │  ┌─────────────────────┐    ┌─────────────────────┐            │    ││
│  │   │  │      AUTH-DB        │    │     ORDER-DB        │            │    ││
│  │   │  │  ┌───────────────┐  │    │  ┌───────────────┐  │            │    ││
│  │   │  │  │  MySQL 8.0    │  │    │  │  MySQL 8.0    │  │            │    ││
│  │   │  │  │  Port: 3306   │  │    │  │  Port: 3306   │  │            │    ││
│  │   │  │  └───────────────┘  │    │  └───────────────┘  │            │    ││
│  │   │  │  ┌───────────────┐  │    │  ┌───────────────┐  │            │    ││
│  │   │  │  │  PVC: 1Gi     │  │    │  │  PVC: 1Gi     │  │            │    ││
│  │   │  │  └───────────────┘  │    │  └───────────────┘  │            │    ││
│  │   │  └─────────────────────┘    └─────────────────────┘            │    ││
│  │   └────────────────────────────────────────────────────────────────┘    ││
│  │                                    │                                     ││
│  │                                    ▼                                     ││
│  │   ┌────────────────────────────────────────────────────────────────┐    ││
│  │   │                 INFRASTRUCTURE TIER                             │    ││
│  │   │  ┌─────────────────────────────────────────────────────────┐   │    ││
│  │   │  │              SERVICE-DISCOVERY (Eureka)                  │   │    ││
│  │   │  │              Port: 8761 | Dashboard: /                   │   │    ││
│  │   │  │              All services register here                  │   │    ││
│  │   │  └─────────────────────────────────────────────────────────┘   │    ││
│  │   └────────────────────────────────────────────────────────────────┘    ││
│  │                                    │                                     ││
│  │                                    ▼                                     ││
│  │   ┌────────────────────────────────────────────────────────────────┐    ││
│  │   │                  APPLICATION TIER                               │    ││
│  │   │  ┌─────────────────────┐    ┌─────────────────────┐            │    ││
│  │   │  │   AUTH-SERVICE      │    │   ORDER-SERVICE     │            │    ││
│  │   │  │   Port: 8081        │    │   Port: 8082        │            │    ││
│  │   │  │   - User auth       │    │   - Order CRUD      │            │    ││
│  │   │  │   - JWT tokens      │    │   - Transactions    │            │    ││
│  │   │  │   → Uses auth-db    │    │   → Uses order-db   │            │    ││
│  │   │  └─────────────────────┘    └─────────────────────┘            │    ││
│  │   └────────────────────────────────────────────────────────────────┘    ││
│  │                                    │                                     ││
│  │                                    ▼                                     ││
│  │   ┌────────────────────────────────────────────────────────────────┐    ││
│  │   │                      EDGE TIER                                  │    ││
│  │   │  ┌─────────────────────────────────────────────────────────┐   │    ││
│  │   │  │                  API-GATEWAY                             │   │    ││
│  │   │  │          Port: 9080 (internal) → NodePort: 30080        │   │    ││
│  │   │  │          - Routes requests to services                   │   │    ││
│  │   │  │          - JWT validation                                │   │    ││
│  │   │  │          - Load balancing                                │   │    ││
│  │   │  └─────────────────────────────────────────────────────────┘   │    ││
│  │   └────────────────────────────────────────────────────────────────┘    ││
│  │                                    │                                     ││
│  └────────────────────────────────────┼────────────────────────────────────┘│
│                                       │                                      │
└───────────────────────────────────────┼──────────────────────────────────────┘
                                        │
                                        ▼
                              ┌───────────────────┐
                              │   EXTERNAL USER   │
                              │  http://<ip>:30080│
                              └───────────────────┘
```

### Request Flow

1. **User** sends request to API Gateway (port 30080)
2. **API Gateway** validates JWT token (if required)
3. **API Gateway** looks up service location from **Eureka**
4. **API Gateway** routes request to appropriate service
5. **Service** processes request, queries **Database** if needed
6. **Response** flows back through the same path

---

## 2. Directory Structure Explained

```
k8s-manifests/
│
├── base/                          # SHARED CONFIGURATION
│   │                              # Resources used by ALL environments
│   │
│   ├── kustomization.yaml         # Lists all base resources
│   ├── namespace.yaml             # Creates 'vk-platform' namespace
│   │
│   ├── jwt-secret.yaml            # JWT signing key (for auth)
│   ├── auth-db-secret.yaml        # Auth database credentials
│   ├── order-db-secret.yaml       # Order database credentials
│   │
│   ├── database-config.yaml       # DB names, hosts, pool settings
│   ├── mysql-config.yaml          # MySQL server tuning
│   └── services-config.yaml       # Eureka URL, service endpoints
│
├── databases/                     # DATABASE DEPLOYMENTS
│   │
│   ├── auth-db/                   # Auth service database
│   │   ├── kustomization.yaml     # Groups these 3 files
│   │   ├── pvc.yaml               # Storage request (1Gi)
│   │   ├── deployment.yaml        # MySQL container definition
│   │   └── service.yaml           # Network endpoint (ClusterIP)
│   │
│   └── order-db/                  # Order service database
│       ├── kustomization.yaml
│       ├── pvc.yaml
│       ├── deployment.yaml
│       └── service.yaml
│
├── service-discovery/             # EUREKA SERVER
│   ├── kustomization.yaml
│   ├── deployment.yaml            # Eureka container
│   └── service.yaml               # Port 8761
│
├── auth-service/                  # AUTHENTICATION SERVICE
│   ├── kustomization.yaml
│   ├── deployment.yaml            # Spring Boot app
│   └── service.yaml               # Port 8081
│
├── order-service/                 # ORDER MANAGEMENT SERVICE
│   ├── kustomization.yaml
│   ├── deployment.yaml            # Spring Boot app
│   └── service.yaml               # Port 8082
│
├── api-gateway/                   # API GATEWAY
│   ├── kustomization.yaml
│   ├── deployment.yaml            # Spring Cloud Gateway
│   └── service.yaml               # Port 9080 → NodePort 30080
│
├── overlays/                      # ENVIRONMENT-SPECIFIC CONFIGS
│   │
│   ├── local/                     # Minikube settings
│   │   └── kustomization.yaml     # 1 replica, NodePort, longer timeouts
│   │
│   ├── staging/                   # Staging settings
│   │   └── kustomization.yaml     # 2 replicas, 5Gi storage
│   │
│   └── production/                # Production settings
│       └── kustomization.yaml     # 3 replicas, more resources
│
├── scripts/                       # AUTOMATION SCRIPTS
│   ├── config.sh                  # Shared variables
│   ├── deploy.sh                  # Deploy to any environment
│   ├── cleanup.sh                 # Remove resources
│   ├── status.sh                  # Check health
│   └── port-forward.sh            # Access services locally
│
├── kustomization.yaml             # ROOT: points to overlays/local
└── README.md                      # Quick start guide
```

---

## 3. Core Kubernetes Concepts

### 3.1 Namespace
**File:** `base/namespace.yaml`

```yaml
apiVersion: v1
kind: Namespace
metadata:
  name: vk-platform      # All our resources live here
```

**What it does:**
- Creates an isolated environment within the cluster
- Resources in different namespaces don't interfere
- Like a "folder" for organizing related resources

**Why we use it:**
- Keeps our microservices separate from system services
- Makes cleanup easy: `kubectl delete namespace vk-platform`

---

### 3.2 Secret
**Files:** `base/*-secret.yaml`

```yaml
apiVersion: v1
kind: Secret
metadata:
  name: auth-db-secret
type: Opaque
stringData:                    # Kubernetes encodes this to base64
  root-password: "MyPassword"
  username: "auth_user"
  password: "AuthPass123"
```

**What it does:**
- Stores sensitive data (passwords, tokens, keys)
- Data is base64 encoded (NOT encrypted by default!)
- Can be mounted as files or environment variables

**How pods use it:**
```yaml
env:
  - name: SPRING_DATASOURCE_PASSWORD
    valueFrom:
      secretKeyRef:
        name: auth-db-secret   # Reference the secret
        key: password          # Get this specific key
```

---

### 3.3 ConfigMap
**Files:** `base/*-config.yaml`

```yaml
apiVersion: v1
kind: ConfigMap
metadata:
  name: database-config
data:
  auth-db-host: "auth-db"      # Service name
  auth-db-port: "3306"
  db-pool-size: "5"
```

**What it does:**
- Stores non-sensitive configuration
- Keeps config separate from container images
- Can be updated without rebuilding images

**How pods use it:**
```yaml
env:
  - name: SPRING_DATASOURCE_HIKARI_MAXIMUM_POOL_SIZE
    valueFrom:
      configMapKeyRef:
        name: database-config
        key: db-pool-size
```

---

### 3.4 PersistentVolumeClaim (PVC)
**Files:** `databases/*/pvc.yaml`

```yaml
apiVersion: v1
kind: PersistentVolumeClaim
metadata:
  name: auth-db-pvc
spec:
  storageClassName: standard    # Minikube's default storage
  accessModes:
    - ReadWriteOnce             # One pod can write at a time
  resources:
    requests:
      storage: 1Gi              # Request 1 gigabyte
```

**What it does:**
- Requests persistent storage from the cluster
- Data survives pod restarts and rescheduling
- Minikube automatically creates a PersistentVolume

**Why databases need it:**
- Without PVC, MySQL data would be lost when pod restarts
- PVC keeps data on the host machine

---

### 3.5 Deployment
**Files:** `*/deployment.yaml`

```yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: auth-service
spec:
  replicas: 2                   # Run 2 identical pods
  selector:
    matchLabels:
      app: auth-service         # Find pods with this label
  template:                     # Pod template
    metadata:
      labels:
        app: auth-service       # Label for selection
    spec:
      containers:
        - name: auth-service
          image: ghcr.io/2025da04290/auth-service:latest
          ports:
            - containerPort: 8081
```

**What it does:**
- Declares desired state (e.g., "I want 2 pods running")
- Kubernetes ensures this state is maintained
- If a pod dies, Deployment creates a new one

**Key sections:**
- `replicas`: Number of identical pods
- `selector`: How to find pods belonging to this deployment
- `template`: Blueprint for creating pods

---

### 3.6 Service
**Files:** `*/service.yaml`

```yaml
apiVersion: v1
kind: Service
metadata:
  name: auth-service
spec:
  type: ClusterIP              # Internal only (default)
  ports:
    - port: 8081               # Service port
      targetPort: 8081         # Container port
  selector:
    app: auth-service          # Route to pods with this label
```

**What it does:**
- Provides stable network endpoint for pods
- Load balances traffic across multiple pods
- Pods can come and go; Service IP stays the same

**Service Types:**
| Type | Description | Use Case |
|------|-------------|----------|
| ClusterIP | Internal only | Databases, internal services |
| NodePort | Exposes on node's IP | Local development access |
| LoadBalancer | External load balancer | Production cloud access |

**DNS Magic:**
- Service `auth-service` in namespace `vk-platform`
- Can be reached at: `auth-service.vk-platform.svc.cluster.local`
- Or simply: `auth-service` (within same namespace)

---

### 3.7 Init Containers
**Used in:** `auth-service`, `order-service`, `api-gateway`

```yaml
initContainers:
  - name: wait-for-db
    image: busybox:1.36
    command:
      - sh
      - -c
      - |
        echo "Waiting for auth-db..."
        until nc -z auth-db 3306; do
          sleep 5
        done
        echo "Database ready!"
```

**What it does:**
- Runs BEFORE the main container starts
- Ensures dependencies are ready
- Main container only starts after ALL init containers succeed

**Why we use them:**
- Spring Boot apps crash if database isn't ready
- Eureka must be running before services can register
- Ensures proper startup order

---

### 3.8 Probes (Health Checks)

```yaml
# Is the app ready to receive traffic?
readinessProbe:
  httpGet:
    path: /actuator/health/readiness
    port: 8081
  initialDelaySeconds: 45      # Wait before first check
  periodSeconds: 10            # Check every 10 seconds

# Is the app alive? If not, restart it
livenessProbe:
  httpGet:
    path: /actuator/health/liveness
    port: 8081
  initialDelaySeconds: 90
  periodSeconds: 30

# Give slow apps time to start
startupProbe:
  httpGet:
    path: /actuator/health
    port: 8081
  periodSeconds: 10
  failureThreshold: 60         # 60 checks × 10s = 10 minutes max
```

**Probe Types:**
| Probe | Purpose | On Failure |
|-------|---------|------------|
| Startup | Allow time for slow starts | Keep checking |
| Readiness | Is it ready for traffic? | Remove from Service |
| Liveness | Is it healthy? | Restart container |

---

## 4. Base Resources Explained

### 4.1 namespace.yaml
Creates the `vk-platform` namespace where all resources live.

### 4.2 jwt-secret.yaml
```yaml
stringData:
  secret: "VkMicroservicesSecretKey..."
```
- Used by auth-service to sign JWT tokens
- Used by api-gateway to validate JWT tokens
- **Must be the same** on both services!

### 4.3 auth-db-secret.yaml & order-db-secret.yaml
```yaml
stringData:
  root-password: "..."    # MySQL root (admin) password
  username: "auth_user"   # Application user
  password: "..."         # Application password
```
- MySQL creates this user on first startup
- Applications connect using these credentials

### 4.4 database-config.yaml
```yaml
data:
  auth-db-name: "auth_db"       # Database name
  auth-db-host: "auth-db"       # Kubernetes Service name
  db-pool-size: "5"             # HikariCP connection pool
```
- Non-sensitive database configuration
- `auth-db-host: "auth-db"` → This is the Service name!

### 4.5 mysql-config.yaml
```yaml
data:
  custom.cnf: |
    [mysqld]
    innodb_buffer_pool_size=256M
    max_connections=100
```
- MySQL server tuning parameters
- Mounted at `/etc/mysql/conf.d/` in MySQL container

### 4.6 services-config.yaml
```yaml
data:
  eureka-url: "http://service-discovery:8761/eureka/"
```
- URL for Eureka service discovery
- All services use this to register themselves

---

## 5. Database Components

### 5.1 PVC (Persistent Volume Claim)

```yaml
spec:
  storageClassName: standard    # Minikube's default
  accessModes:
    - ReadWriteOnce             # Only one pod can mount
  resources:
    requests:
      storage: 1Gi
```

**Flow:**
1. PVC requests storage
2. Kubernetes finds/creates a PersistentVolume (PV)
3. PV is "bound" to the PVC
4. Pod mounts the PVC

### 5.2 Database Deployment

```yaml
spec:
  replicas: 1                   # Only 1 for databases!
  strategy:
    type: Recreate              # Stop old before starting new
```

**Why `replicas: 1`?**
- Multiple MySQL instances can't share the same data files
- For HA databases, use StatefulSet with replication

**Why `strategy: Recreate`?**
- Default is `RollingUpdate` (new pods start while old run)
- With shared storage, this causes data corruption
- `Recreate` ensures only one pod at a time

**Volume Mount:**
```yaml
volumeMounts:
  - name: auth-db-storage
    mountPath: /var/lib/mysql    # MySQL data directory
volumes:
  - name: auth-db-storage
    persistentVolumeClaim:
      claimName: auth-db-pvc     # Reference the PVC
```

### 5.3 Database Service

```yaml
spec:
  type: ClusterIP               # Internal access only
  ports:
    - port: 3306
```

**Why ClusterIP?**
- Databases should NEVER be exposed externally
- Only internal services need to connect
- Use `kubectl port-forward` for debugging

---

## 6. Application Services

### 6.1 Service Discovery (Eureka)

**Purpose:** Service registry - allows services to find each other

**How it works:**
1. Eureka starts and listens on port 8761
2. Other services register: "I'm auth-service at 10.244.0.5:8081"
3. API Gateway asks: "Where is auth-service?"
4. Eureka responds with the IP address

**Configuration:**
```yaml
env:
  - name: EUREKA_CLIENT_REGISTER_WITH_EUREKA
    value: "false"              # Don't register itself
  - name: EUREKA_CLIENT_FETCH_REGISTRY
    value: "false"              # Don't fetch from itself
```

### 6.2 Auth Service

**Purpose:** User authentication and JWT token management

**Dependencies:**
- `auth-db` (MySQL) - stores user data
- `service-discovery` (Eureka) - registers itself

**Init Containers:**
```yaml
initContainers:
  - name: wait-for-db           # First: wait for MySQL
  - name: wait-for-eureka       # Then: wait for Eureka
```

**Database Connection:**
```yaml
env:
  - name: SPRING_DATASOURCE_URL
    value: "jdbc:mysql://auth-db:3306/auth_db"
  - name: SPRING_DATASOURCE_USERNAME
    valueFrom:
      secretKeyRef:
        name: auth-db-secret
        key: username
```

### 6.3 Order Service

**Purpose:** Order management (CRUD operations)

**Similar to auth-service but:**
- Uses `order-db` instead of `auth-db`
- No JWT_SECRET (doesn't issue tokens)

### 6.4 API Gateway

**Purpose:** Single entry point for all external requests

**Features:**
- Routes `/auth/**` → auth-service
- Routes `/order/**` → order-service
- Validates JWT tokens
- Load balances across service instances

**Configuration:**
```yaml
env:
  - name: EUREKA_CLIENT_SERVICEURL_DEFAULTZONE
    valueFrom:
      configMapKeyRef:
        name: services-config
        key: eureka-url
  - name: JWT_SECRET              # Same as auth-service!
    valueFrom:
      secretKeyRef:
        name: jwt-secret
        key: secret
```

**Service Type: NodePort**
```yaml
spec:
  type: NodePort
  ports:
    - port: 80
      targetPort: 9080
      nodePort: 30080            # Accessible on Minikube IP
```

---

## 7. Kustomize Overlays

### 7.1 What is Kustomize?

Kustomize lets you customize Kubernetes configs without modifying originals:
- **Base:** Common resources
- **Overlay:** Environment-specific modifications

### 7.2 How Overlays Work

**overlays/local/kustomization.yaml:**
```yaml
resources:
  - ../../base                  # Include base configs
  - ../../databases/auth-db     # Include database
  - ../../auth-service          # Include services
  # ... etc

patches:
  # Reduce replicas for local dev
  - patch: |-
      - op: replace
        path: /spec/replicas
        value: 1
    target:
      kind: Deployment
      name: auth-service
```

**Result:** Takes base config + applies modifications

### 7.3 Environment Differences

| Setting | Local | Staging | Production |
|---------|-------|---------|------------|
| Replicas | 1 | 2 | 3 |
| PVC Size | 1Gi | 5Gi | 20-50Gi |
| Service Type | NodePort | LoadBalancer | LoadBalancer |
| Resources | Minimal | Medium | High |
| Log Level | DEBUG | INFO | WARN |

---

## 8. Deployment Scripts

### 8.1 config.sh
Shared configuration variables:
```bash
export NAMESPACE="vk-platform"
export ENVIRONMENT="${ENVIRONMENT:-local}"
export POD_READY_TIMEOUT=300
```

### 8.2 deploy.sh
```bash
./scripts/deploy.sh local       # Deploy to Minikube
./scripts/deploy.sh staging     # Deploy to staging
./scripts/deploy.sh production  # Deploy to prod (requires confirmation)
```

**What it does:**
1. Validates kubectl is connected
2. Creates namespace if needed
3. Runs `kubectl apply -k overlays/<env>/`
4. Waits for deployments to be ready
5. Shows status and access URLs

### 8.3 cleanup.sh
```bash
./scripts/cleanup.sh local              # Delete resources
./scripts/cleanup.sh local --keep-pvc   # Keep database data
./scripts/cleanup.sh local --all        # Delete namespace too
```

### 8.4 status.sh
```bash
./scripts/status.sh             # Show all resource status
./scripts/status.sh --watch     # Continuously update
```

### 8.5 port-forward.sh
```bash
./scripts/port-forward.sh all           # Forward all services
./scripts/port-forward.sh eureka        # Just Eureka (8761)
./scripts/port-forward.sh auth-db       # Just auth DB (3306)
```

---

## 9. How Services Connect

### 9.1 Service Discovery Flow

```
1. SERVICE STARTUP
   ┌─────────────────┐
   │  Auth Service   │
   │   Starting...   │
   └────────┬────────┘
            │
            ▼
2. REGISTER WITH EUREKA
   ┌─────────────────┐     POST /eureka/apps/AUTH-SERVICE
   │     Eureka      │ ◄───────────────────────────────────
   │   Registry:     │     {host: "10.244.0.5", port: 8081}
   │ - AUTH-SERVICE  │
   └─────────────────┘

3. API GATEWAY DISCOVERS
   ┌─────────────────┐     GET /eureka/apps
   │   API Gateway   │ ────────────────────►  ┌─────────────┐
   │                 │                         │   Eureka    │
   │  Service Map:   │ ◄────────────────────── │             │
   │ AUTH=10.244.0.5 │     {AUTH: 10.244.0.5}  └─────────────┘
   └─────────────────┘

4. REQUEST ROUTING
   ┌─────────────────┐
   │     Client      │
   │ POST /auth/login│
   └────────┬────────┘
            │
            ▼
   ┌─────────────────┐     Forward to 10.244.0.5:8081
   │   API Gateway   │ ──────────────────────────────►  ┌──────────────┐
   │                 │                                   │ Auth Service │
   │                 │ ◄──────────────────────────────── │              │
   └─────────────────┘     Response                      └──────────────┘
```

### 9.2 Database Connection Flow

```
1. POD STARTS
   ┌─────────────────┐
   │  Auth Service   │
   │     Pod         │
   └────────┬────────┘
            │
            ▼
2. DNS LOOKUP
   "auth-db" → CoreDNS → 10.104.47.3 (Service IP)
            │
            ▼
3. SERVICE ROUTES TO POD
   ┌─────────────────┐
   │  auth-db        │
   │  Service        │──────► ┌─────────────────┐
   │  10.104.47.3    │        │   auth-db Pod   │
   └─────────────────┘        │   10.244.0.10   │
                              │   MySQL:3306    │
                              └─────────────────┘
```

### 9.3 Environment Variables Flow

```
┌──────────────────┐
│    ConfigMap     │
│ database-config  │
│ ─────────────────│
│ db-pool-size: 5  │
└────────┬─────────┘
         │
         ▼
┌──────────────────────────────────────────────┐
│              Auth Service Pod                 │
│                                              │
│  env:                                        │
│    SPRING_DATASOURCE_HIKARI_MAXIMUM_POOL_SIZE│
│    = "5" (from ConfigMap)                    │
│                                              │
│    SPRING_DATASOURCE_PASSWORD                │
│    = "AuthPass" (from Secret)                │
└──────────────────────────────────────────────┘
         ▲
         │
┌────────┴─────────┐
│     Secret       │
│ auth-db-secret   │
│ ─────────────────│
│ password: Auth...│
└──────────────────┘
```

---

## 10. Troubleshooting Guide

### 10.1 Common Issues

**Pod stuck in `Pending`:**
```bash
kubectl describe pod <pod-name> -n vk-platform
```
- Check Events section at bottom
- Usually: insufficient resources or PVC not bound

**Pod in `ImagePullBackOff`:**
```bash
kubectl describe pod <pod-name> -n vk-platform | grep -A5 Events
```
- Image doesn't exist
- Need imagePullSecret for private registry
- Wrong image name/tag

**Pod in `CrashLoopBackOff`:**
```bash
kubectl logs <pod-name> -n vk-platform
kubectl logs <pod-name> -n vk-platform --previous  # Previous crash
```
- Application error (check logs)
- Missing config/secret
- Database connection failure

**Pod `Running` but `0/1 Ready`:**
```bash
kubectl describe pod <pod-name> -n vk-platform
```
- Readiness probe failing
- Application still starting
- Dependency not available

### 10.2 Useful Commands

```bash
# Get all resources
kubectl get all -n vk-platform

# Watch pods in real-time
kubectl get pods -n vk-platform -w

# Get pod details
kubectl describe pod <name> -n vk-platform

# Get logs
kubectl logs <pod-name> -n vk-platform
kubectl logs <pod-name> -n vk-platform -f  # Follow
kubectl logs -l app=auth-service -n vk-platform  # By label

# Get init container logs
kubectl logs <pod-name> -c wait-for-db -n vk-platform

# Execute command in pod
kubectl exec -it <pod-name> -n vk-platform -- /bin/sh

# Port forward
kubectl port-forward svc/service-discovery 8761:8761 -n vk-platform

# Check events
kubectl get events -n vk-platform --sort-by='.lastTimestamp'

# Restart deployment
kubectl rollout restart deployment/auth-service -n vk-platform

# Scale deployment
kubectl scale deployment/auth-service --replicas=3 -n vk-platform
```

### 10.3 Minikube-Specific

```bash
# Check Minikube status
minikube status

# Fix kubeconfig
minikube update-context

# Get Minikube IP
minikube ip

# Access service via Minikube
minikube service api-gateway -n vk-platform --url

# SSH into Minikube VM
minikube ssh

# Check Minikube resources
minikube ssh -- df -h
minikube ssh -- free -m

# Increase Minikube resources (requires restart)
minikube stop
minikube start --memory=8192 --cpus=4
```

---

## Quick Reference

### Access Points (Local/Minikube)

| Service | Internal URL | External Access |
|---------|-------------|-----------------|
| API Gateway | api-gateway:9080 | http://$(minikube ip):30080 |
| Eureka | service-discovery:8761 | `kubectl port-forward svc/service-discovery 8761:8761` |
| Auth Service | auth-service:8081 | `kubectl port-forward svc/auth-service 8081:8081` |
| Order Service | order-service:8082 | `kubectl port-forward svc/order-service 8082:8082` |
| Auth DB | auth-db:3306 | `kubectl port-forward svc/auth-db 3306:3306` |
| Order DB | order-db:3306 | `kubectl port-forward svc/order-db 3307:3306` |

### Important Files to Modify

| Purpose | File |
|---------|------|
| Database passwords | `base/auth-db-secret.yaml`, `base/order-db-secret.yaml` |
| JWT secret | `base/jwt-secret.yaml` |
| Database pool size | `base/database-config.yaml` |
| Replicas/resources | `overlays/<env>/kustomization.yaml` |
| Image tags | Deployment files or overlay patches |

---

**Happy Learning! 🎓**
