#!/usr/bin/env bash

# Disable inherited tracing before handling local credentials.
set +x
set -euo pipefail

cicla_backend_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$cicla_backend_dir"

fail() {
  printf '%s\n' "$1" >&2
  exit 1
}

if [[ -f .env ]]; then
  set -a
  if ! source .env >/dev/null 2>&1; then
    set +a
    fail 'No se pudo cargar backend/.env. Revisá el formato de las asignaciones; los valores con espacios deben ir entre comillas.'
  fi
  set +a
fi

require_value() {
  local cicla_key="$1"
  local cicla_value="${!cicla_key:-}"
  if [[ -z "${cicla_value//[[:space:]]/}" ]]; then
    fail "Falta completar $cicla_key en backend/.env o en el entorno."
  fi
  case "$cicla_value" in
    your-project-account@gmail.com|replace-with-google-app-password|CORREO_DEL_PROYECTO|CONTRASEÑA_DE_APLICACION|CONTRASEÑA_DE_APLICACIÓN)
      fail "Reemplazá el valor de ejemplo de $cicla_key en backend/.env."
      ;;
  esac
}

cicla_profiles="${SPRING_PROFILES_ACTIVE:-}"
cicla_profiles="${cicla_profiles//[[:space:]]/}"
case ",$cicla_profiles," in
  *,smtp,*)
    require_value MAIL_USERNAME
    require_value MAIL_PASSWORD
    if [[ "${MAIL_FROM+x}" == x ]]; then require_value MAIL_FROM; fi
    if [[ "${MAIL_HOST:-smtp.gmail.com}" == smtp.gmail.com && "$MAIL_PASSWORD" == *[[:space:]]* ]]; then
      fail 'La contraseña de aplicación de Gmail en MAIL_PASSWORD debe escribirse sin espacios.'
    fi
    ;;
esac
case ",$cicla_profiles," in
  *,tls,*)
    require_value TLS_KEY_STORE
    require_value TLS_KEY_STORE_PASSWORD
    ;;
esac

command -v docker >/dev/null 2>&1 || fail 'Necesitás Docker para levantar PostgreSQL local.'
command -v java >/dev/null 2>&1 || fail 'Necesitás Java 21 para levantar el backend.'

printf '%s\n' 'Levantando PostgreSQL local…'
docker compose up -d
printf '%s\n' 'Iniciando Cicla backend…'
./mvnw --batch-mode --no-transfer-progress -DskipTests install
exec ./mvnw --projects webapp spring-boot:run "$@"
