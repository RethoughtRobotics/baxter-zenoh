#!/usr/bin/env bash
# Connect to Baxter and run the bridge (the robot's ROS 1 graph on ROS 2).
# Usage: bash connect.sh   (alias: baxter_start)

if [[ " $* " =~ \ (-h|--help)\  ]]; then sed -n '2,/^$/{/^#/s/^# \{0,1\}//p}' "$0"; exit 0; fi
set -e

IMAGE=ghcr.io/rethoughtrobotics/baxter-zenoh:latest

# A second bridge echoes bidirectional topics back and forth and doubles every
# arm command, which starves the robot link.
RUNNING=$(docker ps -q --filter ancestor="$IMAGE")
if [ -n "$RUNNING" ]; then
    echo "ERROR: Baxter bridge already running (container $RUNNING). Stop it first: docker stop $RUNNING" >&2
    exit 1
fi

# The bridge runs the one Zenoh router for the robot. A router another tool started on this port (the
# simulator, a viewer) would take it: the bridge would then route through it and lose the robot when
# that tool's teardown stops it.
if ss -ltnH 'sport = :7447' | grep -q .; then
    echo "ERROR: a Zenoh router already listens on port 7447 (started by the simulator or a viewer)." >&2
    echo "       Stop it first (BaxterSDK: scripts/teardown.sh), then start the bridge." >&2
    exit 1
fi

echo "Bringing up Ethernet connection..."
nmcli connection up Rethink

echo "Verifying connectivity..."
if ! ping -c1 -W2 10.42.0.2 &>/dev/null; then
    echo "ERROR: Cannot reach 10.42.0.2: is the robot on and the cable plugged in?" >&2
    exit 1
fi
echo "Robot is reachable."

SDK_DIR="$(realpath -m "$(dirname "$0")/../FinalProject/baxter_sdk")"
ENV_SH="${SDK_DIR}/scripts/env.sh"
BG_PIDS=()
cleanup() { for p in "${BG_PIDS[@]}"; do kill "$p" 2>/dev/null; wait "$p" 2>/dev/null; done; }
trap cleanup EXIT

CORRECTION_NODE="${SDK_DIR}/scripts/camera_correction_node.py"
# One correction node only: it also publishes the wrist cameras' JPEG copy, and a second one would
# record every wrist frame twice.
if pgrep -f "[c]amera_correction_node.py" >/dev/null; then
    echo "Camera correction node already running."
elif [ -f "$CORRECTION_NODE" ]; then
    echo "Starting camera correction node..."
    # shellcheck source=/dev/null
    (source "$ENV_SH" && python3 "$CORRECTION_NODE") &
    BG_PIDS+=($!)
fi

third_eye_running() {
    pgrep -f "[c]omponent_container.*third_eye" >/dev/null
}
if ! third_eye_running; then
    if grep -qsE 'ZED|STEREOLABS' /sys/bus/usb/devices/*/product \
        || grep -qsx '2b03' /sys/bus/usb/devices/*/idVendor; then
        CAMERA_LOG="${XDG_RUNTIME_DIR:-/tmp}/baxter_teleop/third_eye.log"
        mkdir -p "$(dirname "$CAMERA_LOG")"
        echo "Starting ZED third_eye camera (log: $CAMERA_LOG)..."
        setsid bash -c "source '$ENV_SH' && exec ros2 launch baxter_interface third_eye_zed.launch.py" \
            > "$CAMERA_LOG" 2>&1 < /dev/null &
        BG_PIDS+=($!)
    else
        echo "WARNING: no ZED on USB, third_eye not started."
    fi
fi

echo "Starting bridge..."
docker run --rm --network=host "$IMAGE"
