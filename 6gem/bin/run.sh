#!/usr/bin/env bash
# PARP launcher for the 6Gem (6G-emulation) PC.
# Usage: run.sh <node>
#   node : zenoh | rviz03 | rviz04

NODE="$1"

# ---- EDIT THESE FOR YOUR MACHINE -------------------------------------------
ROS_DISTRO_SETUP="/opt/ros/humble/setup.bash"
RVIZ_DIR="$HOME/parp_rviz"        # where flw_hall_gnn_rm0X.rviz live on this PC
SCENARIO_FILE="${PARP_SCENARIO_FILE:-$HOME/parp_scenario}"

export RMW_IMPLEMENTATION=rmw_zenoh_cpp
export ROS_DOMAIN_ID=130
# Add ZENOH_* vars as needed (see edge_flw/bin/run.sh note).
# ----------------------------------------------------------------------------

# shellcheck disable=SC1090
source "$ROS_DISTRO_SETUP"

case "$NODE" in
  zenoh)
    exec ros2 run rmw_zenoh_cpp rmw_zenohd ;;
  rviz03)
    exec rviz2 -d "$RVIZ_DIR/flw_hall_gnn_rm03.rviz" ;;
  rviz04)
    exec rviz2 -d "$RVIZ_DIR/flw_hall_gnn_rm04.rviz" ;;
  *)
    echo "unknown node: $NODE" >&2; exit 2 ;;
esac
