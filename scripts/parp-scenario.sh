#!/usr/bin/env bash
# Set the current PARP scenario on THIS host (writes the scenario file that
# run.sh reads for run_id / test_bag_name / recorder arg), then optionally
# restart the experiment groups so they pick it up.
#
# Run it on: flw edge server, and inside each robot container. Infra/6gem
# don't embed run_id, so they don't need it.
#
# Usage:
#   parp-scenario.sh <scenario> [supervisord.conf] [group ...]
#
# Examples:
#   # flw edge server:
#   ./parp-scenario.sh s2_ws_loop ../edge_flw/supervisord.conf stage waypoints
#   # inside a robot container:
#   PARP_SCENARIO_FILE=/workspaces/isaac_ros-dev/parp_scenario \
#       ./parp-scenario.sh s2_ws_loop ../robot/supervisord.conf robot

set -e
SCEN="${1:?usage: parp-scenario.sh <scenario> [supervisord.conf] [group ...]}"
SCEN_FILE="${PARP_SCENARIO_FILE:-$HOME/parp_scenario}"

echo "$SCEN" > "$SCEN_FILE"
echo "scenario = '$SCEN'  ->  $SCEN_FILE"

CONF="${2:-}"
if [ -n "$CONF" ]; then
  shift 2
  GROUPS="$*"
  [ -n "$GROUPS" ] || GROUPS="all"
  for g in $GROUPS; do
    if [ "$g" = "all" ]; then
      echo "restarting all programs..."
      supervisorctl -c "$CONF" restart all
    else
      echo "restarting group '$g'..."
      supervisorctl -c "$CONF" restart "$g":\* || true
    fi
  done
else
  echo "(no supervisord.conf given — file written only; restart groups yourself)"
fi
