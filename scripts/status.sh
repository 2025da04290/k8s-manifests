#!/bin/bash
# =============================================================================
# Status Script for VK Microservices Platform
# =============================================================================
# Purpose: Display comprehensive status of all deployed resources
#
# Usage:
#   ./status.sh              # Show status of local environment (default)
#   ./status.sh local        # Show status of local environment
#   ./status.sh staging      # Show status of staging environment
#   ./status.sh production   # Show status of production environment
#   ./status.sh --watch      # Continuously watch status (Ctrl+C to stop)
# =============================================================================

set -e  # Exit on error

# Source configuration
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/config.sh"

# =============================================================================
# ARGUMENT PARSING
# =============================================================================
ENVIRONMENT="${1:-local}"
WATCH_MODE=false

# Parse optional flags
for arg in "$@"; do
    case $arg in
        --watch|-w)
            WATCH_MODE=true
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

# =============================================================================
# STATUS FUNCTIONS
# =============================================================================
show_header() {
    clear
    echo ""
    print_info "============================================"
    print_info "VK Microservices Platform Status"
    print_info "Environment: $ENVIRONMENT"
    print_info "Namespace: $NAMESPACE"
    print_info "Time: $(date '+%Y-%m-%d %H:%M:%S')"
    print_info "============================================"
    echo ""
}

show_pods() {
    print_info "=== PODS ==="
    kubectl get pods -n "$NAMESPACE" -o wide 2>/dev/null || echo "No pods found or namespace doesn't exist"
    echo ""
}

show_services() {
    print_info "=== SERVICES ==="
    kubectl get services -n "$NAMESPACE" 2>/dev/null || echo "No services found"
    echo ""
}

show_deployments() {
    print_info "=== DEPLOYMENTS ==="
    kubectl get deployments -n "$NAMESPACE" 2>/dev/null || echo "No deployments found"
    echo ""
}

show_pvcs() {
    print_info "=== PERSISTENT VOLUME CLAIMS ==="
    kubectl get pvc -n "$NAMESPACE" 2>/dev/null || echo "No PVCs found"
    echo ""
}

show_secrets() {
    print_info "=== SECRETS (names only) ==="
    kubectl get secrets -n "$NAMESPACE" --no-headers 2>/dev/null | awk '{print $1}' || echo "No secrets found"
    echo ""
}

show_configmaps() {
    print_info "=== CONFIGMAPS ==="
    kubectl get configmaps -n "$NAMESPACE" --no-headers 2>/dev/null | awk '{print $1}' || echo "No ConfigMaps found"
    echo ""
}

show_events() {
    print_info "=== RECENT EVENTS (last 10) ==="
    kubectl get events -n "$NAMESPACE" --sort-by='.lastTimestamp' 2>/dev/null | tail -10 || echo "No events found"
    echo ""
}

show_resource_usage() {
    print_info "=== RESOURCE USAGE ==="
    kubectl top pods -n "$NAMESPACE" 2>/dev/null || echo "Metrics server not available (run: minikube addons enable metrics-server)"
    echo ""
}

show_endpoints() {
    print_info "=== SERVICE ENDPOINTS ==="
    kubectl get endpoints -n "$NAMESPACE" 2>/dev/null || echo "No endpoints found"
    echo ""
}

show_access_info() {
    print_info "=== ACCESS INFORMATION ==="

    if [ "$ENVIRONMENT" = "local" ]; then
        # Get Minikube IP
        MINIKUBE_IP=$(minikube ip 2>/dev/null || echo "")

        if [ -n "$MINIKUBE_IP" ]; then
            echo "Minikube IP: $MINIKUBE_IP"
            echo ""
            echo "API Gateway: http://${MINIKUBE_IP}:30080"
            echo ""
            echo "Port-forward commands:"
            echo "  Eureka:      kubectl port-forward svc/service-discovery 8761:8761 -n $NAMESPACE"
            echo "  Auth-DB:     kubectl port-forward svc/auth-db 3306:3306 -n $NAMESPACE"
            echo "  Order-DB:    kubectl port-forward svc/order-db 3307:3306 -n $NAMESPACE"
            echo ""
            echo "Or use: minikube service api-gateway -n $NAMESPACE --url"
        else
            echo "Minikube not running or not accessible"
        fi
    else
        # For cloud environments, get LoadBalancer IP
        API_GATEWAY_IP=$(kubectl get svc api-gateway -n "$NAMESPACE" -o jsonpath='{.status.loadBalancer.ingress[0].ip}' 2>/dev/null || echo "")
        API_GATEWAY_HOSTNAME=$(kubectl get svc api-gateway -n "$NAMESPACE" -o jsonpath='{.status.loadBalancer.ingress[0].hostname}' 2>/dev/null || echo "")

        if [ -n "$API_GATEWAY_IP" ]; then
            echo "API Gateway: http://${API_GATEWAY_IP}"
        elif [ -n "$API_GATEWAY_HOSTNAME" ]; then
            echo "API Gateway: http://${API_GATEWAY_HOSTNAME}"
        else
            echo "API Gateway: LoadBalancer pending or not available"
        fi
    fi
    echo ""
}

show_health() {
    print_info "=== SERVICE HEALTH ==="

    # Check each service
    services=("service-discovery:8761" "auth-service:8081" "order-service:8082" "api-gateway:9080")

    for svc_port in "${services[@]}"; do
        svc=$(echo "$svc_port" | cut -d: -f1)
        port=$(echo "$svc_port" | cut -d: -f2)

        # Get pod name
        pod=$(kubectl get pods -n "$NAMESPACE" -l "app=$svc" -o jsonpath='{.items[0].metadata.name}' 2>/dev/null || echo "")

        if [ -n "$pod" ]; then
            # Check pod status
            status=$(kubectl get pod "$pod" -n "$NAMESPACE" -o jsonpath='{.status.phase}' 2>/dev/null || echo "Unknown")
            ready=$(kubectl get pod "$pod" -n "$NAMESPACE" -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}' 2>/dev/null || echo "Unknown")

            if [ "$status" = "Running" ] && [ "$ready" = "True" ]; then
                echo "  $svc: HEALTHY (Running, Ready)"
            elif [ "$status" = "Running" ]; then
                echo "  $svc: STARTING (Running, Not Ready)"
            else
                echo "  $svc: UNHEALTHY ($status)"
            fi
        else
            echo "  $svc: NOT FOUND"
        fi
    done

    # Check databases
    for db in "auth-db" "order-db"; do
        pod=$(kubectl get pods -n "$NAMESPACE" -l "app=$db" -o jsonpath='{.items[0].metadata.name}' 2>/dev/null || echo "")

        if [ -n "$pod" ]; then
            status=$(kubectl get pod "$pod" -n "$NAMESPACE" -o jsonpath='{.status.phase}' 2>/dev/null || echo "Unknown")
            ready=$(kubectl get pod "$pod" -n "$NAMESPACE" -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}' 2>/dev/null || echo "Unknown")

            if [ "$status" = "Running" ] && [ "$ready" = "True" ]; then
                echo "  $db: HEALTHY (Running, Ready)"
            elif [ "$status" = "Running" ]; then
                echo "  $db: STARTING (Running, Not Ready)"
            else
                echo "  $db: UNHEALTHY ($status)"
            fi
        else
            echo "  $db: NOT FOUND"
        fi
    done
    echo ""
}

# =============================================================================
# MAIN
# =============================================================================
show_full_status() {
    show_header
    show_health
    show_pods
    show_deployments
    show_services
    show_pvcs
    show_access_info
}

main() {
    if [ "$WATCH_MODE" = "true" ]; then
        print_info "Watching status (Ctrl+C to stop)..."
        while true; do
            show_full_status
            sleep 5
        done
    else
        show_full_status

        # Show additional info
        show_events
        show_configmaps
        show_secrets
    fi
}

# Run main function
main "$@"
