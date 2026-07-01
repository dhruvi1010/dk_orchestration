#!/usr/bin/env bash
# PARP launcher for the FLW 5G edge server.
# One script, one arg = which node to run. Supervisor calls this so all the
# "source + cd + read scenario" prep lives in ONE place instead of many tabs.
#
# Usage: run.sh <node> [robot]
#   node : zenoh | vicon | udp | merger | gnn | waypoints
#   robot: rm03 | rm04 | rm05   (only for waypoints)

NODE="$1"
ROBOT="${2:-}"

# ---- EDIT THESE FOR YOUR MACHINE -------------------------------------------
ROS_DISTRO_SETUP="/opt/ros/humble/setup.bash"      # ROS 2 distro on flw
WS="$HOME/RoboFUSE_Dev/ROS2_GNN_Edge"              # colcon workspace
SCENARIO_FILE="${PARP_SCENARIO_FILE:-$HOME/parp_scenario}"

export RMW_IMPLEMENTATION=rmw_zenoh_cpp
export ROS_DOMAIN_ID=130
# IMPORTANT: whatever env vars your interactive terminals set so ROS reaches the
# Zenoh ROUTER (e.g. ZENOH_SESSION_CONFIG_URI / ZENOH_CONFIG / connect endpoint),
# add them here — supervisord children do NOT inherit your shell/.bashrc.
# export ZENOH_SESSION_CONFIG_URI="$HOME/zenoh/SESSION_CONFIG.json5"
# ----------------------------------------------------------------------------

# shellcheck disable=SC1090
source "$ROS_DISTRO_SETUP"
source "$WS/install/setup.bash"
cd "$WS" || exit 1

SCEN="$(cat "$SCENARIO_FILE" 2>/dev/null || echo SCENARIO_UNSET)"

case "$NODE" in
  zenoh)
    exec ros2 run rmw_zenoh_cpp rmw_zenohd ;;
  vicon)
    exec ros2 launch vicon_subscriber vicon.launch.py ;;
  udp)
    cd "$WS/src/PARP_scripts/comms_scripts" || exit 1
    exec python3 udp_echo_server.py ;;
  merger)
    exec ros2 launch gnn_object_segmentation multi_robot_inference_with_rosbag.launch.py \
      run_id:="$SCEN" robot_list:='["rm03","rm04","rm05"]' ;;
  gnn)
    exec ros2 run gnn_inference inference_node --ros-args -p run_id:="$SCEN" ;;
  waypoints)
    [ -n "$ROBOT" ] || { echo "waypoints needs a robot id (rm03/rm04/rm05)"; exit 2; }
    exec ros2 run gnn_object_segmentation waypoints_publisher --ros-args \
      -r __ns:=/"$ROBOT" -p robot_id:="$ROBOT" \
      -p waypoints_file:=waypoints_parp.yaml -p dwell_sec:=5.0 -p loop:=false \
      -p run_id:="$SCEN" ;;
  *)
    echo "unknown node: $NODE" >&2; exit 2 ;;
esac
