#!/usr/bin/env bash

set -euo pipefail

readonly LOG_FILE="./monitor_opencode.log"
readonly DISK_LIMIT=85

required_commands=(date uptime free df ps awk wc)
for command_name in "${required_commands[@]}"; do
    if ! command -v "$command_name" >/dev/null 2>&1; then
        printf '[ERROR] Required command not found: %s\n' "$command_name" >&2
        exit 127
    fi
done

timestamp=$(date --iso-8601=seconds)
uptime_value=$(uptime -p | awk '{$1=""; sub(/^ /, ""); gsub(/ /, "_"); print}')
load_average=$(awk '{print $1 "," $2 "," $3}' /proc/loadavg)
ram_usage=$(free -m | awk '/^Mem:/ {print $3 "/" $2 "MB"}')

disk_usage() {
    df -hP -- "$1" | awk 'NR == 2 {print $3 "/" $2 "(" $5 ")"}'
}

disk_percent() {
    df -P -- "$1" | awk 'NR == 2 {value=$5; sub(/%$/, "", value); print value}'
}

root_usage=$(disk_usage /)
var_usage=$(disk_usage /var)
root_percent=$(disk_percent /)
var_percent=$(disk_percent /var)
top_rss=$(ps -eo pid=,comm=,rss= --sort=-rss | awk '
    NR <= 5 {
        if (NR > 1) printf ","
        printf "%s:%s:%sKB", $1, $2, $3
    }
')

if command -v docker >/dev/null 2>&1; then
    docker_running=$(docker ps -q | wc -l | awk '{$1=$1; print}')
else
    docker_running=NA
fi

printf '%s UPTIME=%s LOAD_AVG=%s RAM=%s DISK_ROOT=%s DISK_VAR=%s TOP_RSS=%s DOCKER_RUNNING=%s\n' \
    "$timestamp" "$uptime_value" "$load_average" "$ram_usage" "$root_usage" \
    "$var_usage" "$top_rss" "$docker_running" >>"$LOG_FILE"

alert=0
if (( root_percent > DISK_LIMIT )); then
    printf '[ALERT] Disk usage for / is %s%% (limit: %s%%)\n' "$root_percent" "$DISK_LIMIT" >&2
    alert=1
fi
if (( var_percent > DISK_LIMIT )); then
    printf '[ALERT] Disk usage for /var is %s%% (limit: %s%%)\n' "$var_percent" "$DISK_LIMIT" >&2
    alert=1
fi

exit "$alert"
