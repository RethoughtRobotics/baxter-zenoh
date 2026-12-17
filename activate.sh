# shellcheck shell=bash
# Source this file to prepare a terminal for Baxter ROS 2 work.
# Usage: source activate.sh   (or via the bax_msgs alias)

# shellcheck source=/dev/null
# Source this file to prepare a terminal for Baxter ROS 2 work.
# Usage: source activate.sh   (or via the bax_msgs alias)

# Auto-detect active or newest supported ROS 2 distro (lyrical, kilted, jazzy).
if [[ -z "${ROS_DISTRO:-}" ]]; then
    for _d in lyrical kilted jazzy; do
        if [[ -f "/opt/ros/${_d}/setup.bash" ]]; then
            ROS_DISTRO="$_d"
            break
        fi
    done
    unset _d
fi
if [[ -z "${ROS_DISTRO:-}" || ! -f "/opt/ros/${ROS_DISTRO}/setup.bash" ]]; then
    echo "ERROR: No supported ROS 2 distro (jazzy, kilted, lyrical) found in /opt/ros" >&2
    return 1 2>/dev/null || exit 1
fi
# shellcheck source=/dev/null
source "/opt/ros/${ROS_DISTRO}/setup.bash"

# Baxter's ROS 2 message types come from the BaxterSDK workspace (see README).
if [[ -z "${BAXTER_SDK:-}" ]]; then
    for _sdk in "$HOME/BaxterSDK" "$HOME/FinalProject/baxter_sdk"; do
        if [[ -f "${_sdk}/install/setup.bash" ]]; then
            BAXTER_SDK="$_sdk"
            break
        fi
    done
    unset _sdk
    BAXTER_SDK="${BAXTER_SDK:-$HOME/BaxterSDK}"
fi
if [[ -f "$BAXTER_SDK/install/setup.bash" ]]; then
    source "$BAXTER_SDK/install/setup.bash"
elif [[ -f "$BAXTER_SDK/.install_${ROS_DISTRO}/setup.bash" ]]; then
    source "$BAXTER_SDK/.install_${ROS_DISTRO}/setup.bash"
else
    echo "Note: Baxter message types unavailable. Build BaxterSDK (see README) or set BAXTER_SDK."
fi

unset ROS_DOMAIN_ID
export RMW_IMPLEMENTATION=rmw_zenoh_cpp

echo ""
echo "  Baxter ROS 2 environment ready"
echo "  --------------------------------"
echo "  ROS:  ${ROS_DISTRO}"
echo "  RMW:  ${RMW_IMPLEMENTATION}"
if [[ -f "$BAXTER_SDK/install/setup.bash" ]]; then
    echo "  Msgs: $BAXTER_SDK"
fi
if docker ps --filter ancestor=ghcr.io/rethoughtrobotics/baxter-zenoh:latest --format "{{.ID}}" 2>/dev/null | grep -q .; then
    echo "  Bridge: running"
else
    echo "  Bridge: not running. Open a new terminal and run baxter_start."
fi
echo ""
