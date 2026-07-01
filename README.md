# PARP orchestration tool (Supervisor + Multivisor)

Replaces the manual multi-terminal run matrix in
[`notion/PARP_commands.csv`](../notion/PARP_commands.csv) /
[`notion/PARP_RUNBOOK.txt`](../notion/PARP_RUNBOOK.txt).

Instead of opening ~20 terminal tabs across 5 machines and typing `source ...`
+ `ros2 ...` by hand every run, each machine runs a small **Supervisor**
instance that knows all its nodes. **Multivisor** then gives you ONE web page
(`http://<flw>:22000`) to start/stop/watch the whole fleet.

**Bonus:** one scenario token (`s1_WS_Single`, `s2_ws_loop`, `s3_ws_diagonal`)
is written to a file and read by every node, so `run_id` (merger, gnn,
waypoints) and `test_bag_name` (nav) and the recorder arg are **always
consistent** for a run — the join key the GNN dataset pipeline depends on.

---

## Layout

```
dk_orchestration/
├── README.md                 <- this file
├── common/multivisor.conf    <- dashboard config (runs on the edge server)
├── scripts/parp-scenario.sh  <- set current scenario + restart groups
├── 6gem/                     <- 6G-emulation PC (zenoh router + RViz)
│   ├── supervisord.conf
│   ├── conf.d/parp.conf
│   └── bin/run.sh
├── edge_flw/                 <- FLW 5G edge server (router,vicon,udp,merger,gnn,waypoints)
│   ├── supervisord.conf
│   ├── conf.d/parp.conf
│   └── bin/run.sh
└── robot/                    <- runs INSIDE each RoboMaster container (nav,radar,recorder)
    ├── supervisord.conf
    ├── conf.d/parp.conf
    └── bin/run.sh
```

Each host: `supervisord.conf` (the instance) → includes `conf.d/*.conf` (process
policy) → programs call `bin/run.sh <node>` (does `source` + `cd` + reads the
scenario + `exec ros2 ...`). All prep from the CSV lives in `run.sh`.

---

## 0. Before you start — EDIT the placeholders

Open each `bin/run.sh` and fix the marked lines for your real setup:

- `ROS_DISTRO_SETUP` — your ROS 2 distro (`/opt/ros/humble/setup.bash`?).
- `WS` — the colcon workspace path (edge: `~/RoboFUSE_Dev/ROS2_GNN_Edge`;
  robot: `/workspaces/isaac_ros-dev`).
- **Zenoh reach:** add whatever env your interactive terminals set so ROS finds
  the Zenoh **router** (e.g. `ZENOH_SESSION_CONFIG_URI`). supervisord children
  do **not** read your `.bashrc`, so if you skip this the nodes launch but never
  discover each other. (These are the configs project memory says to get final
  from Dhruvi — mirror the working ones here.)
- `6gem/bin/run.sh` → `RVIZ_DIR` (where the `flw_hall_gnn_rm0X.rviz` files live).
- `common/multivisor.conf` → real hostnames/IPs for each robot + edge.

Deploy `dk_orchestration/` to each machine (git pull, or `scp -r`). For robots it
must land under the mounted workspace (e.g.
`/workspaces/isaac_ros-dev/src/dk_orchestration/`) so it survives container
restarts.

---

## 1. Install (once per machine)

Native machines (6gem PC, flw edge server):
```bash
pip install supervisor "multivisor[rpc]"     # or: pipx / venv, then use its paths
```
The 6gem PC already has the apt `supervisor`; the user-level pattern here is
still recommended for consistency (see note in `6gem/supervisord.conf`).

Inside each robot container (after `start_cuvslam` + `enter_cuvslam`):
```bash
pip install supervisor "multivisor[rpc]"
```
Central dashboard host (the edge server) also needs the web app:
```bash
pip install "multivisor[web]"
```

---

## 2. Start Supervisor on each machine

**6Gem PC**
```bash
cd dk_orchestration/6gem && mkdir -p run
supervisord -c ./supervisord.conf          # zenoh router auto-starts
```

**FLW edge server**
```bash
cd dk_orchestration/edge_flw && mkdir -p run
supervisord -c ./supervisord.conf          # infra group (router,vicon,udp) auto-starts
```

**Each robot** (host first, then in-container):
```bash
start_cuvslam                              # HOST: bring the container up
enter_cuvslam                              # enter it
export ROBOT=rm03                          # rm04 / rm05 on the others
cd /workspaces/isaac_ros-dev/src/dk_orchestration/robot && mkdir -p run
supervisord -c ./supervisord.conf          # nav/radar/recorder defined, not started yet
```

Check any host:
```bash
supervisorctl -c ./supervisord.conf status
```

---

## 3. Start the Multivisor dashboard (on the edge server)

```bash
cd dk_orchestration/common
export MULTIVISOR_SECRET_KEY="$(head -c16 /dev/urandom | base64)"
multivisor -c ./multivisor.conf
```
Open `http://<flw-host>:22000`. You should see all 5 hosts and every process,
with live status. From here you can start/stop/restart with buttons instead of
`supervisorctl`.

---

## 4. Run one scenario (the daily loop)

Pick a scenario token: `s1_WS_Single` | `s2_ws_loop` | `s3_ws_diagonal`.

**a) Set the scenario** on the edge server and on each robot (writes the file
the nodes read):
```bash
# edge server:
cd dk_orchestration/scripts
./parp-scenario.sh s1_WS_Single

# inside each robot container:
PARP_SCENARIO_FILE=/workspaces/isaac_ros-dev/parp_scenario \
  ./parp-scenario.sh s1_WS_Single
```

**b) Bring the stack up in order** (routers/infra are already auto-running):
```bash
# robots (each container): main stack
supervisorctl -c ./supervisord.conf start robot:*        # nav, radar, recorder

# edge server: perception stage
supervisorctl -c dk_orchestration/edge_flw/supervisord.conf start stage:*   # merger, gnn

# edge server: waypoints LAST — this is what makes the robots move
supervisorctl -c dk_orchestration/edge_flw/supervisord.conf start waypoints:*
```
(Or just click these groups in Multivisor, top to bottom.)

**c) Stop / teardown** (reverse order; give bags time to flush):
```bash
supervisorctl -c dk_orchestration/edge_flw/supervisord.conf stop waypoints:*
supervisorctl -c dk_orchestration/edge_flw/supervisord.conf stop stage:*
supervisorctl -c ./supervisord.conf stop robot:*         # on each robot
# leave infra (routers/vicon/udp) running for the next scenario
```

**d) Switch scenario:** re-run step (a) with the new token — it rewrites the
file and restarts the experiment groups — then repeat (b).

---

## 5. Verify it's healthy

```bash
supervisorctl -c ./supervisord.conf status         # all expected RUNNING
tail -f dk_orchestration/edge_flw/run/data_merger.log # per-node logs live in run/
```
- A node flapping (`BACKOFF`/`FATAL`) → open its `run/<name>.log`; usually a
  missing `source`, wrong `WS` path, or missing Zenoh env in `bin/run.sh`.
- Multivisor shows a host as down → its `multivisor-rpc` (port 9002) isn't
  reachable: check the listener started, firewall, and (robots) container
  networking (`--network host` or `-p 9002:9002`).

---

## Notes / caveats baked into this tool

- **Ordering:** waypoints are `priority=90` and in their own group so they start
  last, matching the CSV's "START LAST".
- **No orphan nodes:** every ROS `launch` program uses `stopsignal=INT` +
  `stopasgroup=true` + `killasgroup=true`, so stopping kills the whole tree.
- **No mid-run restarts:** experiment nodes are `autorestart=false` (a crash
  should surface, not silently restart and corrupt a rosbag / run_id). Only
  infra auto-restarts.
- **RViz** is GUI; left `autostart=false` and only works if supervisord was
  launched from a terminal in your graphical session (DISPLAY inherited).
  Often easier to keep RViz as a manual window.
- **Zenoh router count:** project memory says the intended topology is a
  *single* router on the edge server. This tool keeps a router on the 6gem PC
  too (as your matrix does) — flip `6gem/conf.d/parp.conf` `autostart=false` if
  you move to the single-router design.
```
