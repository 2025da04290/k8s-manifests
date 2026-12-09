#!/bin/bash
# =============================================================================
# Open the tool UIs on your machine (nothing is exposed to the internet)
# =============================================================================
# Usage:  ./scripts/tools.sh grafana | rabbitmq | kibana | prometheus | pinpoint | eureka
#         ./scripts/tools.sh            # lists the tools
# Works on any provider: it only needs kubectl pointed at the cluster.
# =============================================================================
set -e
NS="${NAMESPACE:-vk-platform}"

case "${1:-}" in
  grafana)    SVC=grafana;            MAP=3000:3000;  NOTE="http://localhost:3000   login: admin / GrafanaAdminPass2024";;
  rabbitmq)   SVC=rabbitmq;           MAP=15672:15672; NOTE="http://localhost:15672  login: vk_admin / RabbitAdminPass2024";;
  kibana)     SVC=kibana;             MAP=5601:5601;  NOTE="http://localhost:5601   Discover -> data view 'VK platform logs'";;
  prometheus) SVC=prometheus;         MAP=9090:9090;  NOTE="http://localhost:9090";;
  pinpoint)   SVC=pinpoint-web;       MAP=8079:8080;  NOTE="http://localhost:8079";;
  eureka)     SVC=service-discovery;  MAP=8761:8761;  NOTE="http://localhost:8761";;
  *) echo "Usage: $0 {grafana|rabbitmq|kibana|prometheus|pinpoint|eureka}"; exit 1;;
esac

echo "$NOTE"
echo "Press Ctrl+C to stop."
exec kubectl -n "$NS" port-forward "svc/$SVC" "$MAP"
