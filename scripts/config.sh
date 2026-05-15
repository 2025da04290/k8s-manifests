#!/bin/bash
# =============================================================================
# Configuration File for Deployment Scripts
# =============================================================================
# Purpose: Centralized configuration variables for all deployment scripts
# Modify these values to customize your deployment
#
# Usage: Source this file in other scripts
#   source "$(dirname "$0")/config.sh"
# =============================================================================

# =============================================================================
# NAMESPACE CONFIGURATION
# =============================================================================
# Default namespace for deployment
export NAMESPACE="vk-platform"

# =============================================================================
# ENVIRONMENT SELECTION
# =============================================================================
# Options: local, staging, production
export ENVIRONMENT="${ENVIRONMENT:-local}"

# =============================================================================
# KUBERNETES CONTEXT
# =============================================================================
# Set to your Minikube context or cloud cluster context
export KUBE_CONTEXT="${KUBE_CONTEXT:-minikube}"

# =============================================================================
# IMAGE REGISTRY
# =============================================================================
export REGISTRY="ghcr.io/2025da04290"
export IMAGE_TAG="${IMAGE_TAG:-latest}"

# =============================================================================
# DATABASE CONFIGURATION
# =============================================================================
# Auth Database
export AUTH_DB_NAME="auth_db"
export AUTH_DB_USER="auth_user"
# NOTE: Passwords should be in secrets, not here. These are defaults.
export AUTH_DB_PASSWORD="${AUTH_DB_PASSWORD:-AuthUserPass2024!}"

# Order Database
export ORDER_DB_NAME="order_db"
export ORDER_DB_USER="order_user"
export ORDER_DB_PASSWORD="${ORDER_DB_PASSWORD:-OrderUserPass2024!}"

# =============================================================================
# RESOURCE LIMITS (for local development)
# =============================================================================
export APP_MEMORY_REQUEST="256Mi"
export APP_MEMORY_LIMIT="512Mi"
export APP_CPU_REQUEST="100m"
export APP_CPU_LIMIT="500m"

export DB_MEMORY_REQUEST="256Mi"
export DB_MEMORY_LIMIT="512Mi"
export DB_CPU_REQUEST="100m"
export DB_CPU_LIMIT="500m"

# =============================================================================
# TIMEOUTS
# =============================================================================
# Timeout for waiting for pods to be ready (in seconds)
export POD_READY_TIMEOUT=300
# Timeout for waiting for deployments to complete (in seconds)
export DEPLOYMENT_TIMEOUT=600

# =============================================================================
# SCRIPT BEHAVIOR
# =============================================================================
# Enable verbose output
export VERBOSE="${VERBOSE:-false}"
# Dry run mode (show what would be done without executing)
export DRY_RUN="${DRY_RUN:-false}"

# =============================================================================
# PATHS
# =============================================================================
# Get the directory where this script is located
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export SCRIPT_DIR

# Project root (k8s-manifests directory)
export PROJECT_ROOT="$(dirname "$SCRIPT_DIR")"

# Overlay path based on environment
export OVERLAY_PATH="${PROJECT_ROOT}/overlays/${ENVIRONMENT}"

# =============================================================================
# HELPER FUNCTIONS
# =============================================================================

# Print colored output
print_info() {
    echo -e "\033[0;34m[INFO]\033[0m $1"
}

print_success() {
    echo -e "\033[0;32m[SUCCESS]\033[0m $1"
}

print_warning() {
    echo -e "\033[0;33m[WARNING]\033[0m $1"
}

print_error() {
    echo -e "\033[0;31m[ERROR]\033[0m $1"
}

# Check if a command exists
command_exists() {
    command -v "$1" >/dev/null 2>&1
}

# Wait for a deployment to be ready
wait_for_deployment() {
    local deployment=$1
    local timeout=${2:-$DEPLOYMENT_TIMEOUT}
    print_info "Waiting for deployment '$deployment' to be ready..."
    kubectl rollout status deployment/"$deployment" -n "$NAMESPACE" --timeout="${timeout}s"
}

# Wait for a pod to be ready
wait_for_pod() {
    local label=$1
    local timeout=${2:-$POD_READY_TIMEOUT}
    print_info "Waiting for pod with label '$label' to be ready..."
    kubectl wait --for=condition=Ready pod -l "$label" -n "$NAMESPACE" --timeout="${timeout}s"
}

# Export functions for use in sourcing scripts
export -f print_info print_success print_warning print_error command_exists wait_for_deployment wait_for_pod
