#!/usr/bin/env bash
# One-time setup for Baxter over Ethernet (bash and zsh; ROS 2 Jazzy, Kilted, Lyrical).
# Run once: bash setup.sh

set -eo pipefail

REPO_DIR="$(cd "$(dirname "$0")" && pwd)"

if [[ "${SHELL:-}" == */zsh ]]; then
    SHELL_RC="$HOME/.zshrc"
else
    SHELL_RC="$HOME/.bashrc"
fi

# Auto-detect active or newest installed ROS 2 distro (lyrical, kilted, jazzy).
if [[ -z "${ROS_DISTRO:-}" ]]; then
    for _d in lyrical kilted jazzy; do
        if [[ -f "/opt/ros/${_d}/setup.bash" ]]; then
            ROS_DISTRO="$_d"
            break
        fi
    done
    unset _d
fi
if [[ -z "${ROS_DISTRO:-}" ]]; then
    echo "ERROR: No supported ROS 2 distro (jazzy, kilted, lyrical) found in /opt/ros" >&2
    exit 1
fi

if ! command -v nmcli &>/dev/null; then
    echo "ERROR: nmcli not found. Install NetworkManager first:" >&2
    echo "  sudo apt-get install network-manager" >&2
    exit 1
fi

echo "[1/4] Installing Rethink Ethernet profile..."
sudo cp "$REPO_DIR/Rethink.nmconnection" /etc/NetworkManager/system-connections/Rethink.nmconnection
sudo chown root:root /etc/NetworkManager/system-connections/Rethink.nmconnection
sudo chmod 600 /etc/NetworkManager/system-connections/Rethink.nmconnection
sudo systemctl restart NetworkManager
echo "      Ethernet profile installed."

echo "[2/4] Adding baxter.local to /etc/hosts..."
if grep -qF "baxter.local" /etc/hosts; then
    echo "      Already present, skipping."
else
    echo "10.42.0.2 baxter.local" | sudo tee -a /etc/hosts > /dev/null
    echo "      Done."
fi

ZENOH_PKG="ros-${ROS_DISTRO}-rmw-zenoh-cpp"
echo "[3/4] Installing/updating Zenoh ROS 2 middleware ($ZENOH_PKG)..."
sudo apt-get update -qq
sudo apt-get install -y -q "$ZENOH_PKG" 2>&1 | grep -v "^$" | grep -v "autoremove" | grep -v "automatically installed"
echo "      Zenoh ready."

echo "[4/4] Configuring $SHELL_RC..."
if ! grep -qF "# Baxter Bridge" "$SHELL_RC" 2>/dev/null; then
    cat >> "$SHELL_RC" <<EOF

# Baxter Bridge
alias baxter_start='bash $REPO_DIR/connect.sh'
alias bax_msgs='source $REPO_DIR/activate.sh'
EOF
    echo "      Added baxter_start and bax_msgs aliases."
else
    echo "      Already configured, skipping."
fi

BRIDGE_TAG="$ROS_DISTRO"
[[ "$BRIDGE_TAG" == "lyrical" ]] && BRIDGE_TAG="kilted"
echo ""
echo "Setup complete for ROS 2 ${ROS_DISTRO} (${SHELL_RC})."
echo "Next:"
echo "  source $SHELL_RC"
echo "  docker pull ghcr.io/rethoughtrobotics/baxter-zenoh:${BRIDGE_TAG}"
