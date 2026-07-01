#!/usr/bin/env bash
# PARP launcher INSIDE the RoboMaster isaac_ros-dev container.
# The container must already be up (host ran `start_cuvslam`). This script is
# what the in-container supervisord calls for each node.
#
# Usage: run.sh <node>
#   node : nav | radar | recorder
# Requires env ROBOT=rm03|rm04|rm05 (export before launching supervisord).

NODE="$1"
ROBOT="${ROBOT:?export ROBOT=rm03|rm04|rm05 before starting supervisord}"

# ---- EDIT THESE IF YOUR CONTAINER DIFFERS ----------------------------------
ROS_DISTRO_SETUP="/opt/ros/humble/setup.bash"
WS="/workspaces/isaac_ros-dev"
SCENARIO_FILE="${PARP_SCENARIO_FILE:-$WS/parp_scenario}"

export RMW_IMPLEMENTATION=rmw_zenoh_cpp
export ROS_DOMAIN_ID=130
# Add any ZENOH_* / connect-endpoint vars needed to reach the edge Zenoh router:
# export ZENOH_SESSION_CONFIG_URI="$WS/SESSION_CONFIG.json5"
# ----------------------------------------------------------------------------

# shellcheck disable=SC1090
source "$ROS_DISTRO_SETUP"
source "$WS/install/setup.bash"
cd "$WS" || exit 1

SCEN="$(cat "$SCENARIO_FILE" 2>/dev/null || echo SCENARIO_UNSET)"

case "$NODE" in
  nav)
    exec ros2 launch rona_navigation safety_route_cost_puc_parp_bringup_launch.py \
      test_bag_name:="$SCEN" record_rosbag:=true ;;
  radar)
    exec ros2 launch ti_mmwave_ros2_pkg mmwave_datahdl_socket_launch_6g_demo.py \
      namespace:="$ROBOT" ;;
  recorder)
    cd "$WS/src/isaac_nav/PARP_Recorder" || exit 1
    exec python3 PARP_bag_csv_recorder.py "$SCEN" ;;
  *)
    echo "unknown node: $NODE" >&2; exit 2 ;;
esac
