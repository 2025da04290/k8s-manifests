#!/bin/bash
# =============================================================================
# Deployment Script for VK Microservices Platform
# =============================================================================
# Purpose: Deploy all microservices to Kubernetes using Kustomize
# Supports: local (Minikube), staging, and production environments
#
# Usage:
#   ./deploy.sh                    # Deploy to local/Minikube (default)
#   ./deploy.sh local              # Deploy to local/Minikube
#   ./deploy.sh staging            # Deploy to staging
#   ./deploy.sh production         # Deploy to production (requires confirmation)
#   VERBOSE=true ./deploy.sh       # Enable verbose output
#   DRY_RUN=true ./deploy.sh       # Show what would be deployed without applying
# =============================================================================

set -e  # Exit on error
set -o pipefail  # Exit on pipe failure

# Source configuration
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/config.sh"

# =============================================================================
# ARGUMENT PARSING
# =============================================================================
ENVIRONMENT="${1:-local}"
export ENVIRONMENT
OVERLAY_PATH="${PROJECT_ROOT}/overlays/${ENVIRONMENT}"

# =============================================================================
# VALIDATION
# =============================================================================
validate_prerequisites() {
    print_info "Validating prerequisites..."

    # Check for kubectl
    if ! command_exists kubectl; then
        print_error "kubectl is not installed. Please install it first."
        exit 1
    fi

    # Check for kustomize (kubectl has built-in kustomize, but standalone is faster)
    if ! command_exists kustomize; then
        print_warning "Standalone kustomize not found. Using kubectl's built-in kustomize."
    fi

    # Check overlay exists
    if [ ! -d "$OVERLAY_PATH" ]; then
        print_error "Overlay directory not found: $OVERLAY_PATH"
        print_info "Available environments: $(ls "${PROJECT_ROOT}/overlays" | tr "\n" " ")"
        exit 1
    fi

    # Check Kubernetes connection
    if ! kubectl cluster-info >/dev/null 2>&1; then
        print_error "Cannot connect to Kubernetes cluster."
        print_info "For Minikube, run: minikube start"
        exit 1
    fi

    print_success "All prerequisites validated."
}

# =============================================================================
# PRODUCTION CONFIRMATION
# =============================================================================
confirm_production() {
    if [ "$ENVIRONMENT" = "production" ]; then
        print_warning "You are about to deploy to PRODUCTION!"
        print_warning "This action may affect live services."
        echo ""
        read -p "Type 'DEPLOY' to confirm: " confirmation
        if [ "$confirmation" != "DEPLOY" ]; then
            print_info "Deployment cancelled."
            exit 0
        fi
    fi
}

# =============================================================================
# NAMESPACE CREATION
# =============================================================================
create_namespace() {
    local ns
    case "$ENVIRONMENT" in
        staging)
            ns="vk-platform-staging"
            ;;
        production)
            ns="vk-platform-prod"
            ;;
        *)
            ns="vk-platform"
            ;;
    esac
    NAMESPACE="$ns"
    export NAMESPACE

    print_info "Ensuring namespace '$NAMESPACE' exists..."
    kubectl create namespace "$NAMESPACE" --dry-run=client -o yaml | kubectl apply -f -
}

# =============================================================================
# DEPLOY WITH KUSTOMIZE
# =============================================================================
deploy_with_kustomize() {
    print_info "Deploying to '$ENVIRONMENT' environment..."
    print_info "Using overlay: $OVERLAY_PATH"

    if [ "$DRY_RUN" = "true" ]; then
        print_info "DRY RUN - Showing what would be applied:"
        kubectl kustomize "$OVERLAY_PATH"
        return
    fi

    if [ "$VERBOSE" = "true" ]; then
        kubectl apply -k "$OVERLAY_PATH" --v=5
    else
        kubectl apply -k "$OVERLAY_PATH"
    fi

    print_success "Kustomize resources applied."
}

# =============================================================================
# WAIT FOR DEPLOYMENTS
# =============================================================================
wait_for_deployments() {
    if [ "$DRY_RUN" = "true" ]; then
        return
    fi

    print_info "Waiting for all deployments to be ready..."

    # Wait for databases first (they need more time)
    print_info "Waiting for databases..."
    wait_for_deployment "auth-db" 180 || print_warning "auth-db not ready yet"
    wait_for_deployment "order-db" 180 || print_warning "order-db not ready yet"

    # Wait for service discovery
    print_info "Waiting for service discovery..."
    wait_for_deployment "service-discovery" 180 || print_warning "service-discovery not ready yet"

    # Wait for application services
    print_info "Waiting for application services..."
    wait_for_deployment "auth-service" 300 || print_warning "auth-service not ready yet"
    wait_for_deployment "order-service" 300 || print_warning "order-service not ready yet"

    # Wait for API Gateway
    print_info "Waiting for API Gateway..."
    wait_for_deployment "api-gateway" 180 || print_warning "api-gateway not ready yet"

    print_success "All deployments processed."
}

# =============================================================================
# DISPLAY STATUS
# =============================================================================
display_status() {
    if [ "$DRY_RUN" = "true" ]; then
        return
    fi

    echo ""
    print_info "============================================"
    print_info "Deployment Status"
    print_info "============================================"
    echo ""

    print_info "Pods:"
    kubectl get pods -n "$NAMESPACE" -o wide
    echo ""

    print_info "Services:"
    kubectl get services -n "$NAMESPACE"
    echo ""

    print_info "PersistentVolumeClaims:"
    kubectl get pvc -n "$NAMESPACE"
    echo ""

    # For Minikube local environment, show access URL
    if [ "$ENVIRONMENT" = "local" ]; then
        print_info "============================================"
        print_info "Access Information (Minikube)"
        print_info "============================================"
        echo ""

        # Get Minikube IP
        MINIKUBE_IP=$(minikube ip 2>/dev/null || echo "Unable to get Minikube IP")

        print_info "API Gateway URL: http://${MINIKUBE_IP}:30080"
        print_info "Eureka Dashboard: Run 'kubectl port-forward svc/service-discovery 8761:8761 -n $NAMESPACE'"
        print_info "                  Then access: http://localhost:8761"
        echo ""
        print_info "Or use: minikube service api-gateway -n $NAMESPACE"
    fi
}

# =============================================================================
# MAIN
# =============================================================================
main() {
    echo ""
    print_info "============================================"
    print_info "VK Microservices Platform Deployment"
    print_info "Environment: $ENVIRONMENT"
    print_info "============================================"
    echo ""

    validate_prerequisites
    confirm_production
    create_namespace
    deploy_with_kustomize
    wait_for_deployments
    display_status

    echo ""
    print_success "============================================"
    print_success "Deployment Complete!"
    print_success "============================================"
}

# Run main function
main "$@"
