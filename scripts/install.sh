#!/usr/bin/env bash
set -euo pipefail

echo "=========================================================="
echo "          DAEMON CHOIR - Installation Script"
echo "=========================================================="

if [[ "${OSTYPE:-}" != "linux-gnu"* ]]; then
    echo "Error: DAEMON CHOIR only supports Linux platforms."
    exit 1
fi

if [[ -z "${HOME:-}" ]]; then
    echo "Error: HOME is not set."
    exit 1
fi

if ! command -v cargo >/dev/null 2>&1; then
    echo "Error: cargo is required. Install Rust from https://rustup.rs first."
    exit 1
fi

# Always build/install from the repository root, regardless of the caller's cwd.
REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$REPO_ROOT"

echo "1. Building DAEMON CHOIR binaries..."
cargo build --release --locked

for binary in target/release/conductor target/release/daemon-choir-tui; do
    if [[ ! -x "$binary" ]]; then
        echo "Error: expected build output is missing: $binary"
        exit 1
    fi
done

echo "2. Installing binaries to /usr/local/bin..."
sudo install -m 0755 target/release/conductor /usr/local/bin/daemon-choir
sudo install -m 0755 target/release/daemon-choir-tui /usr/local/bin/daemon-choir-tui

echo "3. Granting kernel capabilities (CAP_BPF, CAP_PERFMON)..."
# Allows unprivileged execution of eBPF programs as specified in §9.3
if sudo setcap 'cap_bpf,cap_perfmon=ep' /usr/local/bin/daemon-choir; then
    echo "✅ Kernel capabilities applied successfully."
else
    echo "⚠️ Warning: Failed to apply setcap. Running daemon might require root privileges."
fi

echo "4. Installing systemd service..."
# Install as user service as per §13.2
USER_SYSTEMD_DIR="$HOME/.config/systemd/user"
mkdir -p "$USER_SYSTEMD_DIR"
install -m 0644 systemd/daemon-choir.service "$USER_SYSTEMD_DIR/daemon-choir.service"

echo "5. Creating default configuration files..."
CONFIG_DIR="$HOME/.config/daemon-choir"
mkdir -p "$CONFIG_DIR"
chmod 0700 "$CONFIG_DIR"
if [[ ! -f "$CONFIG_DIR/daemon-choir.config.toml" ]]; then
    (
        umask 077
        cat << 'EOF' > "$CONFIG_DIR/daemon-choir.config.toml"
[daemon]
window_ms = 50
log_level = "info"
log_format = "pretty"
control_api_port = 9876
simulate = true

[probes]
enabled = ["cpu_sched", "mem_pressure", "net_io", "proc_lifecycle"]

[backends]
[[backends.osc]]
name = "supercollider"
address = "127.0.0.1:57120"

[[mapping]]
source_metric = "cpu.sched.latency_p95"
osc_address = "/choir/voice/0/frequency"
transform = "exponential"
input_range = [0.0, 1.0]
output_range = [220.0, 880.0]

[meta]
schema_version = "1"
EOF
    )
    chmod 0600 "$CONFIG_DIR/daemon-choir.config.toml"
    echo "✅ Default config file created at $CONFIG_DIR/daemon-choir.config.toml"
fi
mkdir -p "$HOME/.local/share/daemon-choir"
chmod 0700 "$HOME/.local/share/daemon-choir"

echo "6. Enabling and starting systemd user service..."
systemctl --user daemon-reload
systemctl --user enable daemon-choir.service
systemctl --user restart daemon-choir.service

echo "=========================================================="
echo "🎉 DAEMON CHOIR successfully installed and configured!"
echo "Check daemon status with: systemctl --user status daemon-choir"
echo "Launch TUI Client with: daemon-choir-tui"
echo "=========================================================="
