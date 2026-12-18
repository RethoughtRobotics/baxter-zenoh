# shellcheck shell=bash
# Source this file to prepare a bash or zsh terminal for Baxter ROS 2 work.
# Usage: source activate.sh   (or via the bax_msgs alias)

if [[ -n "${ZSH_VERSION:-}" ]]; then
    _ros_ext="zsh"
    _act_file="$(eval 'printf "%s" "${(%):-%x}"')"
    _act_dir="$(cd "$(dirname "$_act_file")" && pwd)"
    unset _act_file
else
    _ros_ext="bash"
    _act_dir="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
fi

# Auto-detect active or newest supported ROS 2 distro (lyrical, kilted, jazzy).
if [[ -z "${ROS_DISTRO:-}" ]]; then
    for _d in lyrical kilted jazzy; do
        if [[ -f "/opt/ros/${_d}/setup.${_ros_ext}" ]]; then
            ROS_DISTRO="$_d"
            break
        fi
    done
    unset _d
fi
if [[ -z "${ROS_DISTRO:-}" || ! -f "/opt/ros/${ROS_DISTRO}/setup.${_ros_ext}" ]]; then
    echo "ERROR: No supported ROS 2 distro (jazzy, kilted, lyrical) found in /opt/ros" >&2
    unset _ros_ext _act_dir
    # shellcheck disable=SC2317
    return 1 2>/dev/null || exit 1
fi
# shellcheck source=/dev/null
source "/opt/ros/${ROS_DISTRO}/setup.${_ros_ext}"

# Locate BaxterSDK workspace for ROS 2 messages and .venv-ros packages.
if [[ -z "${BAXTER_SDK:-}" ]]; then
    for _sdk in \
        "$(realpath -m "${_act_dir}/../baxter_sdk")" \
        "$HOME/BaxterSDK" \
        "$HOME/FinalProject/_clean_ws/baxter_sdk" \
        "$HOME/FinalProject/baxter_sdk"; do
        if [[ -f "${_sdk}/install/setup.${_ros_ext}" ]]; then
            BAXTER_SDK="$_sdk"
            break
        fi
    done
    unset _sdk
    BAXTER_SDK="${BAXTER_SDK:-$HOME/BaxterSDK}"
fi
if [[ -f "$BAXTER_SDK/install/setup.${_ros_ext}" ]]; then
    # shellcheck source=/dev/null
    source "$BAXTER_SDK/install/setup.${_ros_ext}"
elif [[ -f "$BAXTER_SDK/.install_${ROS_DISTRO}/setup.${_ros_ext}" ]]; then
    # shellcheck source=/dev/null
    source "$BAXTER_SDK/.install_${ROS_DISTRO}/setup.${_ros_ext}"
else
    echo "Note: Baxter message types unavailable. Build BaxterSDK (see README) or set BAXTER_SDK."
fi

# Expose .venv-ros packages (e.g. ruckig) without overriding system ROS Python.
for _sp in "$BAXTER_SDK"/.venv-ros/lib/python*/site-packages; do
    if [[ -d "$_sp" ]]; then
        case ":${PYTHONPATH:-}:" in
            *":${_sp}:"*) ;;
            *) export PYTHONPATH="${_sp}${PYTHONPATH:+:${PYTHONPATH}}" ;;
        esac
        break
    fi
done
unset _sp _ros_ext _act_dir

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
if docker ps --format '{{.Command}}' 2>/dev/null | grep -q 'run_bridge\.sh'; then
    echo "  Bridge: running"
else
    echo "  Bridge: not running. Open a new terminal and run baxter_start."
fi
echo ""
