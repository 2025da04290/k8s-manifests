#!/bin/bash
# =============================================================================
# Port Forward Script for VK Microservices Platform
# =============================================================================
# Purpose: Setup port forwarding to access services locally
# Useful for: Debugging, accessing Eureka dashboard, database connections
#
# Usage:
#   ./port-forward.sh              # Forward all services (default ports)
#   ./port-forward.sh eureka       # Forward only Eureka (8761)
#   ./port-forward.sh auth-db      # Forward only Auth DB (3306)
#   ./port-forward.sh order-db     # Forward only Order DB (3307)
#   ./port-forward.sh api-gateway  # Forward API Gateway (9080)
#   ./port-forward.sh all          # Forward all services
# =============================================================================

set -e  # Exit on error

# Source configuration
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/config.sh"

# =============================================================================
# PORT CONFIGURATION
# =============================================================================
# Service -> LocalPort:RemotePort
declare -A PORT_MAP=(
    ["service-discovery"]="8761:8761"
    ["api-gateway"]="9080:9080"
    ["auth-service"]="8081:8081"
    ["order-service"]="8082:8082"
    ["auth-db"]="3306:3306"
    ["order-db"]="3307:3306"
)

# PID file location
PID_FILE="/tmp/vk-platform-port-forward.pids"

# =============================================================================
# FUNCTIONS
# =============================================================================
start_port_forward() {
    local service=$1
    local ports=${PORT_MAP[$service]}

    if [ -z "$ports" ]; then
        print_error "Unknown service: $service"
        return 1
    fi

    local local_port=$(echo "$ports" | cut -d: -f1)
    local remote_port=$(echo "$ports" | cut -d: -f2)

    # Check if port is already in use
    if lsof -i ":$local_port" >/dev/null 2>&1; then
        print_warning "Port $local_port is already in use. Skipping $service."
        return 0
    fi

    print_info "Forwarding $service: localhost:$local_port -> pod:$remote_port"

    kubectl port-forward "svc/$service" "$local_port:$remote_port" -n "$NAMESPACE" &
    local pid=$!
    echo "$service:$pid" >> "$PID_FILE"

    # Wait a moment to check if port-forward started successfully
    sleep 1
    if ! kill -0 "$pid" 2>/dev/null; then
        print_error "Failed to start port-forward for $service"
        return 1
    fi

    print_success "$service forwarding started (PID: $pid)"
}

stop_all_forwards() {
    print_info "Stopping all port forwards..."

    if [ -f "$PID_FILE" ]; then
        while IFS=: read -r service pid; do
            if [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null; then
                print_info "Stopping $service (PID: $pid)"
                kill "$pid" 2>/dev/null || true
            fi
        done < "$PID_FILE"
        rm -f "$PID_FILE"
    fi

    # Also kill any remaining port-forward processes for this namespace
    pkill -f "kubectl port-forward.*-n $NAMESPACE" 2>/dev/null || true

    print_success "All port forwards stopped."
}

show_status() {
    print_info "Active port forwards:"
    echo ""

    if [ -f "$PID_FILE" ]; then
        while IFS=: read -r service pid; do
            if [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null; then
                local ports=${PORT_MAP[$service]}
                local local_port=$(echo "$ports" | cut -d: -f1)
                echo "  $service: localhost:$local_port (PID: $pid)"
            fi
        done < "$PID_FILE"
    else
        echo "  No active port forwards."
    fi
    echo ""
}

show_help() {
    echo "Usage: $0 [service|command]"
    echo ""
    echo "Services:"
    echo "  service-discovery  Forward Eureka dashboard (localhost:8761)"
    echo "  api-gateway        Forward API Gateway (localhost:9080)"
    echo "  auth-service       Forward Auth Service (localhost:8081)"
    echo "  order-service      Forward Order Service (localhost:8082)"
    echo "  auth-db            Forward Auth DB MySQL (localhost:3306)"
    echo "  order-db           Forward Order DB MySQL (localhost:3307)"
    echo ""
    echo "Commands:"
    echo "  all                Forward all services"
    echo "  stop               Stop all port forwards"
    echo "  status             Show active port forwards"
    echo "  help               Show this help message"
    echo ""
    echo "Aliases:"
    echo "  eureka             Same as service-discovery"
    echo ""
    echo "Examples:"
    echo "  $0 eureka          # Forward Eureka only"
    echo "  $0 all             # Forward all services"
    echo "  $0 stop            # Stop all forwards"
}

# =============================================================================
# MAIN
# =============================================================================
main() {
    local target="${1:-all}"

    # Handle aliases
    case "$target" in
        eureka)
            target="service-discovery"
            ;;
    esac

    # Handle commands
    case "$target" in
        stop)
            stop_all_forwards
            exit 0
            ;;
        status)
            show_status
            exit 0
            ;;
        help|--help|-h)
            show_help
            exit 0
            ;;
        all)
            print_info "Starting port forwards for all services..."
            echo ""

            # Clear old PID file
            rm -f "$PID_FILE"
            touch "$PID_FILE"

            for service in "${!PORT_MAP[@]}"; do
                start_port_forward "$service"
            done

            echo ""
            print_success "All port forwards started!"
            echo ""
            print_info "Access points:"
            echo "  Eureka Dashboard:  http://localhost:8761"
            echo "  API Gateway:       http://localhost:9080"
            echo "  Auth Service:      http://localhost:8081"
            echo "  Order Service:     http://localhost:8082"
            echo "  Auth DB (MySQL):   localhost:3306"
            echo "  Order DB (MySQL):  localhost:3307"
            echo ""
            print_info "Press Ctrl+C to stop all port forwards, or run: $0 stop"
            echo ""

            # Wait for interrupt
            trap stop_all_forwards EXIT INT TERM
            wait
            ;;
        *)
            if [ -n "${PORT_MAP[$target]}" ]; then
                rm -f "$PID_FILE"
                touch "$PID_FILE"
                start_port_forward "$target"

                echo ""
                local ports=${PORT_MAP[$target]}
                local local_port=$(echo "$ports" | cut -d: -f1)
                print_info "Access: localhost:$local_port"
                print_info "Press Ctrl+C to stop, or run: $0 stop"

                trap stop_all_forwards EXIT INT TERM
                wait
            else
                print_error "Unknown service or command: $target"
                echo ""
                show_help
                exit 1
            fi
            ;;
    esac
}

# Run main function
main "$@"
