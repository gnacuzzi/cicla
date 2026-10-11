#!/usr/bin/env bash
set +x
set -euo pipefail

cicla_root="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

usage() {
  cat <<'EOF'
Uso: ./run.sh [ios|chrome|android|ID_DISPOSITIVO] [opciones de flutter run]

Levanta PostgreSQL, el backend y Flutter. En macOS usa iPhone por defecto;
en otros sistemas, Chrome. Ejemplos:
  ./run.sh
  ./run.sh chrome
  ./run.sh android

El backend carga backend/.env. API_BASE_URL cambia la URL usada por Flutter;
BACKEND_HEALTH_URL cambia el endpoint local de salud (por defecto puerto 8080).
Ctrl+C detiene Flutter y el backend iniciado por este script.
PostgreSQL queda encendido y conserva sus datos.
EOF
}

case "${1:-}" in
  -h|--help) usage; exit 0 ;;
esac

fail() { printf '%s\n' "$1" >&2; exit 1; }

cicla_target="${1:-}"
if [[ -z "$cicla_target" ]]; then
  if [[ "$(uname -s)" == Darwin ]]; then cicla_target=ios; else cicla_target=chrome; fi
else
  shift
fi
if [[ "$cicla_target" == ios && "$(uname -s)" != Darwin ]]; then
  fail 'El simulador de iPhone requiere macOS y Xcode. Usá ./run.sh chrome o un ID de dispositivo.'
fi
for cicla_tool in docker java flutter curl python3; do
  command -v "$cicla_tool" >/dev/null 2>&1 || fail "Falta instalar $cicla_tool."
done

cicla_backend_pid=''
cleanup() {
  if [[ -n "$cicla_backend_pid" ]]; then
    printf '\n%s\n' 'Deteniendo el backend…'
    # The backend has its own process group, including Maven and Spring Boot.
    kill -TERM -- "-$cicla_backend_pid" 2>/dev/null || kill -TERM "$cicla_backend_pid" 2>/dev/null || true
    wait "$cicla_backend_pid" 2>/dev/null || true
  fi
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

if ! docker info >/dev/null 2>&1; then
  if [[ "$(uname -s)" == Darwin ]]; then
    printf '%s\n' 'Abriendo Docker Desktop…'
    open -a Docker || fail 'No se pudo abrir Docker Desktop. Abrilo y volvé a ejecutar el script.'
    for ((cicla_attempt=0; cicla_attempt<60; cicla_attempt++)); do
      if docker info >/dev/null 2>&1; then break; fi
      sleep 2
    done
  fi
  docker info >/dev/null 2>&1 || fail 'Docker no está disponible. Inicialo y volvé a ejecutar el script.'
fi

printf '%s\n' 'Preparando dependencias de Flutter…'
(cd "$cicla_root/mobile" && flutter pub get)

cicla_health_url="${BACKEND_HEALTH_URL:-http://127.0.0.1:8080/api/health}"
backend_ready() {
  curl --fail --silent --max-time 2 "$cicla_health_url" >/dev/null 2>&1
}

if backend_ready; then
  printf '%s\n' 'Usando el backend que ya está iniciado.'
else
  cicla_log="$(mktemp "${TMPDIR:-/tmp}/cicla-backend.XXXXXX")"
  printf 'Iniciando backend. Log: %s\n' "$cicla_log"
  python3 -c 'import os, sys; os.setsid(); os.execvp("bash", ["bash", sys.argv[1]])' \
    "$cicla_root/backend/scripts/run_local.sh" >"$cicla_log" 2>&1 &
  cicla_backend_pid=$!
  for ((cicla_attempt=0; cicla_attempt<120; cicla_attempt++)); do
    if ! kill -0 "$cicla_backend_pid" 2>/dev/null; then
      tail -n 60 "$cicla_log" >&2
      fail 'El backend no pudo iniciar. Revisá el log indicado arriba.'
    fi
    if backend_ready; then break; fi
    sleep 2
  done
  if ! backend_ready; then
    tail -n 60 "$cicla_log" >&2
    fail 'El backend no estuvo listo a tiempo. Revisá el log indicado arriba.'
  fi
fi

cd "$cicla_root/mobile"
case "$cicla_target" in
  ios)
    API_BASE_URL="${API_BASE_URL:-http://127.0.0.1:8080}" bash scripts/run_ios_simulator.sh "$@"
    ;;
  android)
    cicla_device="$(flutter devices --machine | python3 -c '
import json, sys
devices = [d for d in json.load(sys.stdin) if d.get("targetPlatform", "").startswith("android") and d.get("emulator")]
if not devices:
    sys.exit("No hay un emulador Android iniciado. Abrilo desde Android Studio y volvé a ejecutar el script.")
print(devices[0]["id"])
')"
    flutter run -d "$cicla_device" --dart-define="API_BASE_URL=${API_BASE_URL:-http://10.0.2.2:8080}" "$@"
    ;;
  *)
    flutter run -d "$cicla_target" --dart-define="API_BASE_URL=${API_BASE_URL:-http://127.0.0.1:8080}" "$@"
    ;;
esac
