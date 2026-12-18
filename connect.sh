#!/usr/bin/env bash
# Connect to Baxter and run the bridge (the robot's ROS 1 graph on ROS 2).
# Usage: bash connect.sh   (alias: baxter_start)

if [[ " $* " =~ \ (-h|--help)\  ]]; then sed -n '2,/^$/{/^#/s/^# \{0,1\}//p}' "$0"; exit 0; fi
set -e

# Detect host ROS 2 distro so the bridge image matches (jazzy or kilted; lyrical uses kilted bridge).
if [[ -z "${ROS_DISTRO:-}" ]]; then
    for _d in lyrical kilted jazzy; do
        if [[ -f "/opt/ros/${_d}/setup.bash" ]]; then
            ROS_DISTRO="$_d"
            break
        fi
    done
    unset _d
fi

TAG="${BAXTER_BRIDGE_TAG:-}"
if [[ -z "$TAG" ]]; then
    case "${ROS_DISTRO:-}" in
        jazzy) TAG="jazzy" ;;
        kilted|lyrical) TAG="kilted" ;;
        *) TAG="latest" ;;
    esac
fi
IMAGE="ghcr.io/rethoughtrobotics/baxter-zenoh:${TAG}"

# Check for any running bridge container regardless of image tag.
RUNNING=$(docker ps --format '{{.ID}} {{.Command}}' 2>/dev/null | awk '/run_bridge\.sh/{print $1}')
if [ -n "$RUNNING" ]; then
    # shellcheck disable=SC2086
    echo "ERROR: Baxter bridge already running. Stop it first: docker stop" $RUNNING >&2
    exit 1
fi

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

# Resolve BaxterSDK workspace for optional ZED third_eye camera bringup.
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
SDK_DIR="${BAXTER_SDK:-}"
if [[ -z "$SDK_DIR" ]]; then
    for _cand in \
        "$(realpath -m "${SCRIPT_DIR}/../baxter_sdk")" \
        "$HOME/BaxterSDK" \
        "$HOME/FinalProject/_clean_ws/baxter_sdk" \
        "$HOME/FinalProject/baxter_sdk"; do
        if [[ -f "${_cand}/scripts/env.sh" ]]; then
            SDK_DIR="$_cand"
            break
        fi
    done
    unset _cand
fi

ENV_SH="${SDK_DIR}/scripts/env.sh"
BG_PIDS=()
cleanup() { for p in "${BG_PIDS[@]}"; do kill "$p" 2>/dev/null; wait "$p" 2>/dev/null; done; }
trap cleanup EXIT

third_eye_running() {
    pgrep -f "[c]omponent_container.*third_eye|[r]ealsense2_camera_node.*third_eye" >/dev/null
}
if [[ -f "$ENV_SH" ]] && ! third_eye_running; then
    CAMERA_LOG="${XDG_RUNTIME_DIR:-/tmp}/baxter_teleop/third_eye.log"
    mkdir -p "$(dirname "$CAMERA_LOG")"
    if grep -qsE 'ZED|STEREOLABS' /sys/bus/usb/devices/*/product \
        || grep -qsx '2b03' /sys/bus/usb/devices/*/idVendor; then
        echo "Starting ZED third_eye camera (log: $CAMERA_LOG)..."
        setsid bash -c "source '$ENV_SH' && exec ros2 launch baxter_interface third_eye_zed.launch.py" \
            > "$CAMERA_LOG" 2>&1 < /dev/null &
        BG_PIDS+=($!)
    elif grep -qsE 'RealSense' /sys/bus/usb/devices/*/product; then
        THIRD_EYE_YAML="${SDK_DIR}/src/baxter_interface/config/third_eye.yaml"
        echo "Starting RealSense third_eye camera (log: $CAMERA_LOG)..."
        setsid bash -c "source '$ENV_SH' && exec ros2 launch realsense2_camera rs_launch.py camera_namespace:=cameras camera_name:=third_eye config_file:='$THIRD_EYE_YAML'" \
            > "$CAMERA_LOG" 2>&1 < /dev/null &
        BG_PIDS+=($!)
    else
        echo "WARNING: no ZED or RealSense camera detected on USB, third_eye not started."
    fi
fi

echo "Starting bridge ($IMAGE)..."
docker run --rm --network=host "$IMAGE"
