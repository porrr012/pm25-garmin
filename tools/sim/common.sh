# Shared settings for the simulator scripts. Source it, do not run it.
# SDK: the newest Connect IQ SDK; KEY: the developer key (override with KEY=...).
SDK=$(ls -d "$HOME/Library/Application Support/Garmin/ConnectIQ/Sdks/"*/bin 2>/dev/null | tail -1)
KEY=${KEY:-$HOME/.garmin/developer_key.der}
ROOT=$(cd "$(dirname "$0")/../.." && pwd)
OUT=${OUT:-$ROOT/bin/sim}
mkdir -p "$OUT"
