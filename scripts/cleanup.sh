#!/bin/bash
# =============================================================================
# Cleanup Script for VK Microservices Platform
# =============================================================================
# Purpose: Remove all deployed resources from Kubernetes
# Supports: Selective cleanup or full environment cleanup
#
# Usage:
#   ./cleanup.sh                   # Cleanup local environment (default)
#   ./cleanup.sh local             # Cleanup local environment
#   ./cleanup.sh staging           # Cleanup staging environment
#   ./cleanup.sh production        # Cleanup production (requires confirmation)
#   ./cleanup.sh local --keep-pvc  # Cleanup but keep PVCs (preserve data)
#   ./cleanup.sh local --all       # Delete namespace and all resources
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
KEEP_PVC=false
DELETE_ALL=false

# Parse optional flags
for arg in "$@"; do
    case $arg in
        --keep-pvc)
            KEEP_PVC=true
            ;;
        --all)
            DELETE_ALL=true
            ;;
    esac
done

# Set namespace based on environment
case "$ENVIRONMENT" in
    staging)
        NAMESPACE="vk-platform-staging"
        ;;
    production)
        NAMESPACE="vk-platform-prod"
        ;;
    *)
        NAMESPACE="vk-platform"
        ;;
esac
export NAMESPACE

OVERLAY_PATH="${PROJECT_ROOT}/overlays/${ENVIRONMENT}"

# =============================================================================
# PRODUCTION CONFIRMATION
# =============================================================================
confirm_production() {
    if [ "$ENVIRONMENT" = "production" ]; then
        print_warning "You are about to DELETE resources from PRODUCTION!"
        print_warning "This action is IRREVERSIBLE and may cause service disruption."
        echo ""
        read -p "Type 'DELETE-PRODUCTION' to confirm: " confirmation
        if [ "$confirmation" != "DELETE-PRODUCTION" ]; then
            print_info "Cleanup cancelled."
            exit 0
        fi
    fi
}

# =============================================================================
# CHECK NAMESPACE EXISTS
# =============================================================================
check_namespace() {
    if ! kubectl get namespace "$NAMESPACE" >/dev/null 2>&1; then
        print_warning "Namespace '$NAMESPACE' does not exist. Nothing to clean up."
        exit 0
    fi
}

# =============================================================================
# CLEANUP RESOURCES
# =============================================================================
cleanup_deployments() {
    print_info "Deleting deployments..."

    # Delete in reverse dependency order
    kubectl delete deployment api-gateway -n "$NAMESPACE" --ignore-not-found=true
    kubectl delete deployment auth-service -n "$NAMESPACE" --ignore-not-found=true
    kubectl delete deployment order-service -n "$NAMESPACE" --ignore-not-found=true
    kubectl delete deployment service-discovery -n "$NAMESPACE" --ignore-not-found=true
    kubectl delete deployment auth-db -n "$NAMESPACE" --ignore-not-found=true
    kubectl delete deployment order-db -n "$NAMESPACE" --ignore-not-found=true

    print_success "Deployments deleted."
}

cleanup_services() {
    print_info "Deleting services..."

    kubectl delete service api-gateway -n "$NAMESPACE" --ignore-not-found=true
    kubectl delete service auth-service -n "$NAMESPACE" --ignore-not-found=true
    kubectl delete service order-service -n "$NAMESPACE" --ignore-not-found=true
    kubectl delete service service-discovery -n "$NAMESPACE" --ignore-not-found=true
    kubectl delete service auth-db -n "$NAMESPACE" --ignore-not-found=true
    kubectl delete service order-db -n "$NAMESPACE" --ignore-not-found=true

    print_success "Services deleted."
}

cleanup_configmaps() {
    print_info "Deleting ConfigMaps..."

    kubectl delete configmap database-config -n "$NAMESPACE" --ignore-not-found=true
    kubectl delete configmap mysql-config -n "$NAMESPACE" --ignore-not-found=true
    kubectl delete configmap services-config -n "$NAMESPACE" --ignore-not-found=true
    # Delete generated ConfigMaps
    kubectl delete configmap -l "app.kubernetes.io/part-of=vk-microservices-platform" -n "$NAMESPACE" --ignore-not-found=true

    print_success "ConfigMaps deleted."
}

cleanup_secrets() {
    print_info "Deleting Secrets..."

    kubectl delete secret jwt-secret -n "$NAMESPACE" --ignore-not-found=true
    kubectl delete secret ghcr-secret -n "$NAMESPACE" --ignore-not-found=true
    kubectl delete secret auth-db-secret -n "$NAMESPACE" --ignore-not-found=true
    kubectl delete secret order-db-secret -n "$NAMESPACE" --ignore-not-found=true

    print_success "Secrets deleted."
}

cleanup_pvcs() {
    if [ "$KEEP_PVC" = "true" ]; then
        print_warning "Keeping PersistentVolumeClaims (--keep-pvc flag set)."
        print_info "PVCs preserved:"
        kubectl get pvc -n "$NAMESPACE" 2>/dev/null || true
        return
    fi

    print_info "Deleting PersistentVolumeClaims..."
    print_warning "This will DELETE all database data!"

    kubectl delete pvc auth-db-pvc -n "$NAMESPACE" --ignore-not-found=true
    kubectl delete pvc order-db-pvc -n "$NAMESPACE" --ignore-not-found=true

    print_success "PVCs deleted."
}

cleanup_with_kustomize() {
    print_info "Cleaning up using Kustomize..."

    if [ -d "$OVERLAY_PATH" ]; then
        kubectl delete -k "$OVERLAY_PATH" --ignore-not-found=true || true
    else
        print_warning "Overlay path not found: $OVERLAY_PATH"
        print_info "Falling back to manual cleanup..."
    fi
}

cleanup_namespace() {
    if [ "$DELETE_ALL" = "true" ]; then
        print_info "Deleting namespace '$NAMESPACE'..."
        print_warning "This will delete ALL resources in the namespace!"
        kubectl delete namespace "$NAMESPACE" --ignore-not-found=true

        # Wait for namespace to be fully deleted
        print_info "Waiting for namespace to be deleted..."
        while kubectl get namespace "$NAMESPACE" >/dev/null 2>&1; do
            sleep 2
        done

        print_success "Namespace deleted."
    else
        print_info "Namespace '$NAMESPACE' preserved (use --all to delete)."
    fi
}

# =============================================================================
# DISPLAY STATUS
# =============================================================================
display_status() {
    if [ "$DELETE_ALL" = "true" ]; then
        print_info "Namespace was deleted, no resources to show."
        return
    fi

    echo ""
    print_info "Remaining resources in namespace '$NAMESPACE':"
    echo ""

    print_info "Pods:"
    kubectl get pods -n "$NAMESPACE" 2>/dev/null || echo "No pods found"
    echo ""

    print_info "Services:"
    kubectl get services -n "$NAMESPACE" 2>/dev/null || echo "No services found"
    echo ""

    print_info "PersistentVolumeClaims:"
    kubectl get pvc -n "$NAMESPACE" 2>/dev/null || echo "No PVCs found"
}

# =============================================================================
# MAIN
# =============================================================================
main() {
    echo ""
    print_info "============================================"
    print_info "VK Microservices Platform Cleanup"
    print_info "Environment: $ENVIRONMENT"
    print_info "Namespace: $NAMESPACE"
    print_info "Keep PVCs: $KEEP_PVC"
    print_info "Delete All: $DELETE_ALL"
    print_info "============================================"
    echo ""

    confirm_production
    check_namespace

    # Option 1: Use Kustomize for cleanup (recommended)
    # cleanup_with_kustomize

    # Option 2: Manual cleanup (more control)
    cleanup_deployments
    cleanup_services
    cleanup_configmaps
    cleanup_secrets
    cleanup_pvcs
    cleanup_namespace

    display_status

    echo ""
    print_success "============================================"
    print_success "Cleanup Complete!"
    print_success "============================================"
}

# Run main function
main "$@"
