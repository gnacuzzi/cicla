"""Failed prerequisites or readiness must never launch the app."""
import importlib.util
import argparse
import json
import os
from pathlib import Path
import socket
import subprocess
import threading
import tempfile
import unittest
from unittest.mock import patch

spec = importlib.util.spec_from_file_location("cicla_dev", Path(__file__).parents[1] / "dev.py")
dev = importlib.util.module_from_spec(spec)
spec.loader.exec_module(dev)


class DevTests(unittest.TestCase):
    def setUp(self):
        env = patch.dict(os.environ, {"CICLA_API_PORT": "8080", "CICLA_DB_PORT": "55432"})
        env.start()
        self.addCleanup(env.stop)

    def test_ios_on_non_mac_fails_before_docker(self):
        with patch.object(dev.platform, "system", return_value="Linux"), patch.object(dev, "run") as run:
            with self.assertRaisesRegex(dev.SetupError, "macOS"):
                dev.main(["ios"])
            run.assert_not_called()

    def test_check_does_not_start_or_stop_containers(self):
        with patch.object(dev, "require"), patch.object(dev, "check_port"), patch.object(dev, "run") as run:
            dev.main(["backend", "--check"])
            dev.main(["stop", "--check"])
            for call in run.call_args_list:
                self.assertNotIn("up", call.args[0])
                self.assertNotIn("stop", call.args[0])

    def test_stop_preserves_database_volume(self):
        with patch.object(dev, "require"), patch.object(dev, "run") as run:
            dev.main(["stop"])
            command = run.call_args.args[0]
            self.assertEqual(command[-3:], ["stop", "backend", "postgres"])
            self.assertNotIn("down", command)
            self.assertNotIn("-v", command)

    def lifecycle(self, health):
        # Patch OS calls only; exercise actual orchestration and ordering.
        self.events = []
        def record(command, **kwargs):
            self.events.append(command)
            return ""
        patches = [patch.object(dev, "require"),
                   patch.object(dev, "flutter_command", return_value="flutter"),
                   patch.object(dev, "select_frontend", return_value={"command": ["flutter", "run"], "env": {}}),
                   patch.object(dev, "check_port"),
                   patch.object(dev, "run", side_effect=record),
                   patch.object(dev, "check_health", side_effect=health),
                   patch.object(dev.subprocess, "run")]
        for item in patches:
            item.start()
            self.addCleanup(item.stop)

    def test_frontend_waits_for_health_and_uses_lockfile(self):
        self.lifecycle(lambda port: self.events.append("healthy"))
        dev.main(["android"])
        self.assertLess(self.events.index("healthy"), self.events.index(["flutter", "run"]))
        self.assertTrue(any("--enforce-lockfile" in event for event in self.events))

    def test_failed_health_never_launches_frontend(self):
        self.lifecycle(dev.SetupError("API no disponible"))
        with self.assertRaises(dev.SetupError):
            dev.main(["android"])
        self.assertNotIn(["flutter", "run"], self.events)

    def test_failed_dependencies_never_start_containers(self):
        def fail_pub(command, **kwargs):
            if "pub" in command:
                raise subprocess.CalledProcessError(1, command)
            return ""
        self.lifecycle(None)
        with patch.object(dev, "run", side_effect=fail_pub) as run:
            with self.assertRaises(subprocess.CalledProcessError):
                dev.main(["android"])
            self.assertFalse(any("up" in call.args[0] for call in run.call_args_list))

    def test_port_conflict_has_actionable_error(self):
        with socket.socket() as listener:
            listener.bind(("127.0.0.1", 0))
            with patch.object(dev, "run", return_value=""):
                with self.assertRaisesRegex(dev.SetupError, "ocupado"):
                    dev.check_port(listener.getsockname()[1], "backend")

    def test_flutter_mismatch_has_installation_hint(self):
        with patch.object(dev, "require"), \
                patch.object(dev, "run", return_value='{"frameworkVersion":"0.0.0"}'):
            with self.assertRaisesRegex(dev.SetupError, "FLUTTER_BIN"):
                dev.flutter_command()

    def test_recently_stopped_service_can_release_its_port(self):
        listener = socket.socket()
        self.addCleanup(listener.close)
        listener.bind(("127.0.0.1", 0))
        port = listener.getsockname()[1]
        timer = threading.Timer(0.1, listener.close)
        timer.start()
        self.addCleanup(timer.join)
        dev.available_port(port, "Puerto ocupado")

    def test_ports_cannot_overlap(self):
        with patch.dict(os.environ, {"CICLA_DB_PORT": "8080"}), \
                patch.object(dev, "require"), patch.object(dev, "run"):
            with self.assertRaisesRegex(dev.SetupError, "distintos"):
                dev.main(["backend", "--check"])

    def android_args(self, **overrides):
        values = {"device": None, "emulator": None}
        values.update(overrides)
        return argparse.Namespace(**values)

    def test_android_reuses_emulator_and_ignores_physical_phone(self):
        devices = [{"id": "phone", "targetPlatform": "android-arm64", "emulator": False},
                   {"id": "emulator-5554", "targetPlatform": "android-x64", "emulator": True}]
        with patch.object(dev, "android_tool", return_value="adb"), \
                patch.object(dev, "run", return_value=json.dumps(devices)) as run:
            selected = dev.select_android(self.android_args(), "flutter")
        self.assertEqual(selected["device"], "emulator-5554")
        self.assertEqual(run.call_count, 1)

    def test_single_configured_avd_is_selected_without_booting(self):
        with patch.object(dev, "android_tool", side_effect=lambda name: name), \
                patch.object(dev, "run", side_effect=["[]", "Pixel_9\n"]) as run:
            selected = dev.select_android(self.android_args(), "flutter")
        self.assertEqual(selected["avd"], "Pixel_9")
        self.assertIsNone(selected["device"])
        self.assertFalse(any("--launch" in call.args[0] for call in run.call_args_list))

    def test_android_check_never_boots_avd_or_starts_services(self):
        def output(command, **kwargs):
            if "devices" in command:
                return "[]"
            if "-list-avds" in command:
                return "Pixel_9\n"
            return ""
        with patch.object(dev, "require"), patch.object(dev, "flutter_command", return_value="flutter"), \
                patch.object(dev, "android_tool", side_effect=lambda name: name), \
                patch.object(dev, "check_port"), patch.object(dev, "run", side_effect=output) as run:
            dev.main(["android", "--check"])
        for call in run.call_args_list:
            self.assertNotIn("--launch", call.args[0])
            self.assertNotIn("up", call.args[0])
            self.assertNotIn("pub", call.args[0])

    def test_multiple_avds_require_an_explicit_choice(self):
        with patch.object(dev, "android_tool", side_effect=lambda name: name), \
                patch.object(dev, "run", side_effect=["[]", "Pixel_9\nPixel_8\n"]):
            with self.assertRaisesRegex(dev.SetupError, "--emulator"):
                dev.select_android(self.android_args(), "flutter")

    def test_requested_avd_is_selected(self):
        with patch.object(dev, "android_tool", side_effect=lambda name: name), \
                patch.object(dev, "run", side_effect=["[]", "Pixel_9\nPixel_8\n"]):
            selected = dev.select_android(self.android_args(emulator="Pixel_8"), "flutter")
        self.assertEqual(selected["avd"], "Pixel_8")

    def test_missing_avd_has_device_manager_instructions(self):
        with patch.object(dev, "android_tool", side_effect=lambda name: name), \
                patch.object(dev, "run", side_effect=["[]", ""]):
            with self.assertRaisesRegex(dev.SetupError, "Device Manager"):
                dev.select_android(self.android_args(), "flutter")

    def test_boot_wait_selects_the_requested_avd_and_waits_until_ready(self):
        devices = [{"id": "emulator-5554"}, {"id": "emulator-5556"}]
        boot_states = iter(["0", "1"])
        def adb_output(adb, device, *args):
            if args == ("emu", "avd", "name"):
                return "Other\nOK" if device == "emulator-5554" else "Pixel_9\nOK"
            return next(boot_states)
        selected = {"adb": "adb", "device": None, "avd": "Pixel_9"}
        with patch.object(dev, "run") as run, patch.object(dev, "android_devices", return_value=devices), \
                patch.object(dev, "adb_output", side_effect=adb_output), \
                patch.object(dev.time, "monotonic", return_value=0), patch.object(dev.time, "sleep") as sleep:
            device = dev.ready_android("flutter", selected, 180)
        self.assertEqual(device, "emulator-5556")
        run.assert_called_once_with(["flutter", "emulators", "--launch", "Pixel_9"], cwd=dev.MOBILE)
        sleep.assert_called_once_with(2)

    def test_android_boot_has_a_bounded_timeout(self):
        selected = {"adb": "adb", "device": "emulator-5554", "avd": None}
        with patch.object(dev.time, "monotonic", side_effect=[0, 181]):
            with self.assertRaisesRegex(dev.SetupError, "--boot-timeout"):
                dev.ready_android("flutter", selected, 180)

    def test_defaults_match_host_platform(self):
        for host, expected in [("Darwin", "ios"), ("Windows", "android"), ("Linux", "android")]:
            with self.subTest(host=host), patch.object(dev.platform, "system", return_value=host), \
                    patch.object(dev, "require"), patch.object(dev, "run"), \
                    patch.object(dev, "check_port"), patch.object(dev, "flutter_command"), \
                    patch.object(dev, "select_frontend") as select:
                dev.main(["--check"])
                self.assertEqual(select.call_args.args[0].target, expected)

    def test_sdk_tools_are_found_in_windows_local_app_data(self):
        with tempfile.TemporaryDirectory() as temp:
            adb = Path(temp) / "Android" / "Sdk" / "platform-tools" / "adb.exe"
            adb.parent.mkdir(parents=True)
            adb.touch()
            with patch.dict(os.environ, {"LOCALAPPDATA": temp, "ANDROID_HOME": "", "ANDROID_SDK_ROOT": ""}), \
                    patch.object(dev.sys, "platform", "win32"), patch.object(dev.shutil, "which", return_value=None):
                self.assertEqual(dev.android_tool("adb"), str(adb.resolve()))

    def test_android_uses_emulator_host_address_and_configured_api_port(self):
        self.lifecycle(lambda port: None)
        with patch.dict(os.environ, {"CICLA_API_PORT": "18080"}), \
                patch.object(dev, "select_frontend", return_value={"android": {}, "env": {}}), \
                patch.object(dev, "ready_android", return_value="emulator-5554"):
            dev.main(["android"])
        command = self.events[-1]
        self.assertIn("--dart-define=API_BASE_URL=http://10.0.2.2:18080", command)
        self.assertIn("--no-pub", command)


if __name__ == "__main__":
    unittest.main()
