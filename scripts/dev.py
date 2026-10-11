#!/usr/bin/env python3
"""Start Cicla locally using only Python's standard library."""

import argparse
import json
import os
from pathlib import Path
import platform
import shutil
import socket
import subprocess
import sys
import time
import urllib.error
import urllib.request


ROOT = Path(__file__).resolve().parent.parent
MOBILE = ROOT / "mobile"
COMPOSE = ["docker", "compose", "--project-directory", str(ROOT / "backend"),
           "-f", str(ROOT / "backend" / "docker-compose.yml"), "--profile", "app"]


class SetupError(Exception):
    pass


def run(command, *, capture=False, cwd=ROOT, env=None):
    result = subprocess.run(command, cwd=cwd, env=env, check=True, text=True,
                            stdout=subprocess.PIPE if capture else None)
    return result.stdout.strip() if capture else ""


def require(tool):
    executable = shutil.which(tool)
    if not executable:
        raise SetupError("Falta instalar {} y agregarlo al PATH. Ver README.md.".format(tool))
    # Resolve flutter.bat explicitly on Windows, and relative SDK paths elsewhere.
    return str(Path(executable).resolve())


def port_number(value):
    try:
        number = int(value)
        if 1 <= number <= 65535:
            return number
    except ValueError:
        pass
    raise SetupError("Puerto inválido: {}. Usá un número de 1 a 65535.".format(value))


def available_port(port, message):
    # Docker Desktop can take a moment to release host ports after `stop`.
    for attempt in range(10):
        with socket.socket() as probe:
            if sys.platform != "win32":
                probe.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
            try:
                probe.bind(("127.0.0.1", port))
                return
            except OSError as error:
                if attempt == 9:
                    raise SetupError(message) from error
        time.sleep(0.2)


def check_port(port, service):
    # A running container from this Compose project may already own the port.
    container = run(COMPOSE + ["ps", "--status", "running", "-q", service], capture=True)
    if not container:
        available_port(port,
                       "El puerto {} está ocupado por otro proceso. Detené el backend/base anterior "
                       "o cambiá CICLA_API_PORT / CICLA_DB_PORT antes de reintentar.".format(port))


def flutter_command():
    executable = require(os.environ.get("FLUTTER_BIN", "flutter"))
    expected = (ROOT / ".flutter-version").read_text().strip()
    installed = json.loads(run([executable, "--version", "--machine"], capture=True))
    actual = installed.get("frameworkVersion")
    if actual != expected:
        raise SetupError(
            "Este repositorio usa Flutter {} y tenés {}. Instalá la versión indicada en "
            ".flutter-version o apuntá FLUTTER_BIN a ese SDK; ver README.md.".format(expected, actual)
        )
    return executable


def android_tool(name):
    """Find SDK tools on all three host systems, including custom SDK paths."""
    executable = shutil.which(name)
    if executable:
        return str(Path(executable).resolve())
    sdk_roots = [os.environ.get("ANDROID_HOME"), os.environ.get("ANDROID_SDK_ROOT"),
                 str(Path.home() / "Library" / "Android" / "sdk"),
                 str(Path.home() / "Android" / "Sdk")]
    if os.environ.get("LOCALAPPDATA"):
        sdk_roots.append(str(Path(os.environ["LOCALAPPDATA"]) / "Android" / "Sdk"))
    folder = "emulator" if name == "emulator" else "platform-tools"
    filename = name + (".exe" if sys.platform == "win32" else "")
    for root in sdk_roots:
        if root:
            candidate = Path(root) / folder / filename
            if candidate.is_file():
                return str(candidate.resolve())
    raise SetupError(
        "No se encontró {}. Instalá Android Studio con Android Emulator y Platform-Tools. "
        "Si el SDK está en otra ruta, indicá ANDROID_HOME; ver README.md.".format(name)
    )


def android_devices(flutter):
    devices = json.loads(run([flutter, "devices", "--machine"], capture=True, cwd=MOBILE))
    return [device for device in devices
            if device.get("targetPlatform", "").startswith("android") and device.get("emulator")]


def adb_output(adb, device, *arguments):
    try:
        result = subprocess.run([adb, "-s", device] + list(arguments), cwd=MOBILE,
                                capture_output=True, text=True, timeout=5)
        return result.stdout.strip() if result.returncode == 0 else ""
    except (OSError, subprocess.TimeoutExpired):
        return ""


def avd_name(adb, device):
    lines = adb_output(adb, device, "emu", "avd", "name").splitlines()
    return lines[0] if lines else ""


def select_android(args, flutter):
    """Choose a running emulator or an installed AVD; never boot during --check."""
    adb = android_tool("adb")
    devices = android_devices(flutter)
    if args.device:
        matches = [device for device in devices if device["id"] == args.device]
        if not matches:
            raise SetupError("No hay un emulador Android iniciado con ese --device. Usá --emulator para iniciar un AVD.")
        return {"adb": adb, "device": matches[0]["id"], "avd": None}
    if args.emulator:
        matches = [device for device in devices if avd_name(adb, device["id"]) == args.emulator]
        if len(matches) == 1:
            return {"adb": adb, "device": matches[0]["id"], "avd": args.emulator}
        if len(matches) > 1:
            raise SetupError("Hay varias instancias de ese AVD; elegí una con --device.")
    elif len(devices) == 1:
        return {"adb": adb, "device": devices[0]["id"], "avd": None}
    elif len(devices) > 1:
        raise SetupError("Hay varios emuladores Android iniciados. Elegí uno con --device: {}".format(
            ", ".join(device["id"] for device in devices)))
    emulator = android_tool("emulator")
    avds = run([emulator, "-list-avds"], capture=True).splitlines()
    avds = [avd.strip() for avd in avds if avd.strip()]
    if args.emulator:
        if args.emulator not in avds:
            raise SetupError("El AVD {} no existe. Disponibles: {}".format(args.emulator, ", ".join(avds)))
        chosen = args.emulator
    elif not avds:
        raise SetupError("Creá un dispositivo virtual en Android Studio > Device Manager antes de ejecutar el script.")
    elif len(avds) > 1:
        raise SetupError("Hay varios AVD disponibles. Elegí uno con --emulator: {}".format(", ".join(avds)))
    else:
        chosen = avds[0]
    print("Emulador Android disponible para iniciar: {}".format(chosen), flush=True)
    return {"adb": adb, "device": None, "avd": chosen}


def ready_android(flutter, selected, timeout):
    if not selected["device"]:
        print("Iniciando emulador Android {}...".format(selected["avd"]), flush=True)
        run([flutter, "emulators", "--launch", selected["avd"]], cwd=MOBILE)
    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        for device in android_devices(flutter):
            if selected["device"]:
                matches = device["id"] == selected["device"]
            else:
                matches = avd_name(selected["adb"], device["id"]) == selected["avd"]
            if matches and adb_output(selected["adb"], device["id"], "shell", "getprop", "sys.boot_completed") == "1":
                return device["id"]
        time.sleep(2)
    raise SetupError("El emulador Android no terminó de iniciar en {} segundos. Revisá Android Studio/virtualización "
                     "o aumentá --boot-timeout.".format(timeout))


def select_frontend(args, flutter, api_port):
    env = os.environ.copy()
    env["FLUTTER_BIN"] = flutter
    if args.target == "ios":
        if platform.system() != "Darwin":
            raise SetupError("iOS requiere macOS y Xcode. En Windows/Linux usá android.")
        require("bash")
        if args.device:
            env["IOS_SIMULATOR_UDID"] = args.device
        script = str(MOBILE / "scripts" / "run_ios_simulator.sh")
        run(["bash", script, "--check"], env=env)
        env["API_BASE_URL"] = "http://127.0.0.1:{}".format(api_port)
        return {"command": ["bash", script, "--no-pub"], "env": env}
    return {"android": select_android(args, flutter), "env": env}


def check_health(api_port):
    url = "http://127.0.0.1:{}/api/health".format(api_port)
    try:
        with urllib.request.urlopen(url, timeout=5) as response:
            health = json.load(response)
        if all(health.get(key) == "UP" for key in ("status", "application", "database")):
            print("API y PostgreSQL listos: {}".format(url), flush=True)
            return
    except (urllib.error.URLError, ValueError, OSError):
        pass
    raise SetupError("La API no confirmó aplicación y base en UP. Revisá los logs del backend.")


def main(argv=None):
    parser = argparse.ArgumentParser(description="Iniciar Cicla con PostgreSQL y backend en Docker.")
    parser.add_argument("target", nargs="?", default="ios" if platform.system() == "Darwin" else "android",
                        choices=["ios", "android", "backend", "stop"])
    parser.add_argument("--device", help="UDID del iPhone simulado o ID del emulador Android")
    parser.add_argument("--emulator", help="Nombre del AVD Android que se debe iniciar")
    parser.add_argument("--boot-timeout", type=int, default=180, help="Espera máxima del arranque Android, en segundos")
    parser.add_argument("--check", action="store_true", help="Verificar requisitos sin iniciar servicios")
    args = parser.parse_args(argv)
    if args.target == "ios" and platform.system() != "Darwin":
        raise SetupError("iOS requiere macOS y Xcode. En Windows/Linux usá android.")
    if args.boot_timeout <= 0:
        raise SetupError("--boot-timeout debe ser mayor que cero.")
    if args.emulator and (args.target != "android" or args.device):
        raise SetupError("Usá --emulator con el destino android y sin --device.")
    require("docker")
    run(["docker", "info"], capture=True)
    run(COMPOSE + ["version"], capture=True)
    if args.target == "stop":
        if args.check:
            print("Docker disponible. No se detuvieron servicios.")
            return
        run(COMPOSE + ["stop", "backend", "postgres"])
        print("Servicios detenidos. Los datos de PostgreSQL se conservan.")
        return
    api_port = port_number(os.environ.get("CICLA_API_PORT", "8080"))
    db_port = port_number(os.environ.get("CICLA_DB_PORT", "55432"))
    if api_port == db_port:
        raise SetupError("CICLA_API_PORT y CICLA_DB_PORT deben ser distintos.")
    frontend = None
    if args.target != "backend":
        flutter = flutter_command()
        frontend = select_frontend(args, flutter, api_port)
    check_port(api_port, "backend")
    check_port(db_port, "postgres")
    if args.check:
        print("Requisitos verificados. No se iniciaron servicios.")
        return
    if frontend:
        run([flutter, "pub", "get", "--enforce-lockfile"], cwd=MOBILE)
    print("Iniciando PostgreSQL y backend (la primera compilación puede tardar)...", flush=True)
    try:
        run(COMPOSE + ["up", "-d", "--build", "--wait", "--wait-timeout", "180", "backend"])
        check_health(api_port)
    except (subprocess.CalledProcessError, SetupError):
        subprocess.run(COMPOSE + ["logs", "--tail", "60", "backend", "postgres"], cwd=ROOT)
        raise
    if frontend:
        try:
            command = frontend.get("command")
            if "android" in frontend:
                device = ready_android(flutter, frontend["android"], args.boot_timeout)
                command = [flutter, "run", "--no-pub", "-d", device,
                           "--dart-define=API_BASE_URL=http://10.0.2.2:{}".format(api_port)]
            run(command, cwd=MOBILE, env=frontend["env"])
        finally:
            print("Para detener backend y base: python3 scripts/dev.py stop", flush=True)


if __name__ == "__main__":
    try:
        main()
    except KeyboardInterrupt:
        print("\nEjecución interrumpida. Los servicios Docker se conservan; usá scripts/dev.py stop.")
        sys.exit(130)
    except (SetupError, subprocess.CalledProcessError, json.JSONDecodeError, OSError) as error:
        print("\nNo se pudo iniciar Cicla: {}".format(error), file=sys.stderr)
        sys.exit(1)
