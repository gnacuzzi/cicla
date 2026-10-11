#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."

if [[ "$(uname -s)" != "Darwin" ]]; then
  echo "El simulador de iOS requiere macOS y Xcode." >&2
  exit 1
fi

flutter_bin="${FLUTTER_BIN:-flutter}"
for tool in "$flutter_bin" python3 xcrun; do
  if ! command -v "$tool" >/dev/null; then
    echo "Falta instalar $tool." >&2
    exit 1
  fi
done

# Xcode 27 moved the simulator UI to Device Hub; older Xcode uses Simulator.
developer_dir="${DEVELOPER_DIR:-$(xcode-select -p)}"
if [[ ! -x "$developer_dir/usr/bin/simctl" ]]; then
  echo "Xcode no está seleccionado. Abrilo y completá la instalación inicial." >&2
  echo "Luego: sudo xcode-select --switch /Applications/Xcode.app/Contents/Developer" >&2
  echo "      sudo xcodebuild -runFirstLaunch" >&2
  exit 1
fi
if ! xcrun xcodebuild -checkFirstLaunchStatus >/dev/null 2>&1; then
  echo "Completá la instalación inicial de Xcode: sudo xcodebuild -runFirstLaunch" >&2
  exit 1
fi
simulator_app="$(dirname "$developer_dir")/Applications/DeviceHub.app"
if [[ ! -d "$simulator_app" ]]; then
  simulator_app="$developer_dir/Applications/DeviceHub.app"
fi
if [[ ! -d "$simulator_app" ]]; then
  simulator_app="$developer_dir/Applications/Simulator.app"
fi
if [[ ! -d "$simulator_app" ]]; then
  echo "No se encontró Device Hub ni Simulator en el Xcode seleccionado." >&2
  exit 1
fi

# Select only available iPhone simulators, never a physical phone.
simulator_id="$(xcrun simctl list devices available --json | python3 -c '
import json, os, sys
devices = [device for runtime, items in json.load(sys.stdin)["devices"].items()
           if ".iOS-" in runtime for device in items
           if device.get("isAvailable") and device["name"].startswith("iPhone")]
requested = os.environ.get("IOS_SIMULATOR_UDID")
if requested:
    devices = [device for device in devices if device["udid"] == requested]
else:
    devices.sort(key=lambda device: (device["state"] != "Booted",
                                    device["name"] != "iPhone 17 Pro"))
if not devices:
    sys.exit("No hay un iPhone simulado disponible. Revisá los runtimes y dispositivos en Xcode / Device Hub.")
print(devices[0]["udid"])
')"

if [[ "${1:-}" == "--check" ]]; then
  echo "Xcode y simulador de iOS disponibles: $simulator_id"
  exit 0
fi

xcrun simctl bootstatus "$simulator_id" -b
open "$simulator_app" --args -CurrentDeviceUDID "$simulator_id"

api_base_url="${API_BASE_URL:-http://127.0.0.1:8080}"
echo "Ejecutando Cicla en el iPhone simulado $simulator_id"
echo "Backend: $api_base_url (debe estar iniciado junto con PostgreSQL)."
exec "$flutter_bin" run -d "$simulator_id" --dart-define="API_BASE_URL=$api_base_url" "$@"
