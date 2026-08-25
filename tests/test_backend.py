import importlib.machinery
import importlib.util
import os
from pathlib import Path
import tempfile
import unittest


SCRIPT = Path(__file__).parents[1] / "bin/ajazz-keyboard"
loader = importlib.machinery.SourceFileLoader("ajazz_keyboard", str(SCRIPT))
spec = importlib.util.spec_from_loader(loader.name, loader)
backend = importlib.util.module_from_spec(spec)
loader.exec_module(backend)


class ProtocolTests(unittest.TestCase):
    def test_feature_collection_parser(self):
        descriptor = bytes.fromhex("0613ff0901a101750895408103b100c0")
        self.assertIn((0xFF13, 0x0001), backend.hid_collections(descriptor))

    def test_static_effect_payload(self):
        payload = backend.effect_payload({
            "effect": "static",
            "color": "#12abef",
            "brightness": 5,
            "speed": 3,
            "direction": "left",
            "rainbow": False,
            "power": True,
        })
        self.assertEqual(len(payload), 64)
        self.assertEqual(payload[:4], bytes((0x01, 0x12, 0xAB, 0xEF)))
        self.assertEqual(payload[8:12], bytes((0, 5, 3, 0)))
        self.assertEqual(payload[14:16], b"\xaa\x55")

    def test_captured_handshake_shape(self):
        transaction = backend.lighting_transaction(backend.DEFAULT_STATE)
        self.assertEqual([item[0] for item in transaction], [
            "set", "get", "set", "get", "set", "set", "get", "set", "get"
        ])
        self.assertEqual(transaction[0][1][:9], bytes((4, 0x18, 0, 0, 0, 0, 0, 0, 0)))
        self.assertEqual(transaction[2][1][:9], bytes((4, 0x13, 0, 0, 0, 0, 0, 0, 1)))
        self.assertEqual(transaction[5][1][:2], bytes((4, 0x02)))
        self.assertEqual(transaction[7][1][:2], bytes((4, 0xF0)))

    def test_state_round_trip(self):
        with tempfile.TemporaryDirectory() as directory:
            target = Path(directory) / "state.json"
            previous = os.environ.get("AJAZZ_KEYBOARD_STATE")
            os.environ["AJAZZ_KEYBOARD_STATE"] = str(target)
            try:
                state = dict(backend.DEFAULT_STATE)
                state["color"] = "#00ff88"
                backend.save_state(state)
                self.assertEqual(backend.load_state()["color"], "#00ff88")
            finally:
                if previous is None:
                    del os.environ["AJAZZ_KEYBOARD_STATE"]
                else:
                    os.environ["AJAZZ_KEYBOARD_STATE"] = previous


def make_device(vid, pid, name="AK820", interface=None, collections=(), writable=True):
    return {
        "path": "/dev/hidraw-test",
        "name": name,
        "vid": vid,
        "pid": pid,
        "vidHex": f"{vid:04x}",
        "pidHex": f"{pid:04x}",
        "interface": interface,
        "collections": [
            {"usagePage": f"{page:04x}", "usage": f"{usage:04x}"}
            for page, usage in collections
        ],
        "writable": writable,
    }


STANDARD_BT_COLLECTIONS = (
    (0x0001, 0x0006), (0x0001, 0x0080), (0x0001, 0x0002),
    (0x000C, 0x0001), (0x0001, 0x000E),
)
VENDOR_COLLECTION = ((0xFF13, 0x0001),)


class CandidateSelectionTests(unittest.TestCase):
    def test_bluetooth_device_is_controllable(self):
        device = make_device(
            backend.VID_SONIX, backend.PID_BLUETOOTH, name="AK820 MAX-1",
            collections=STANDARD_BT_COLLECTIONS,
        )
        result = backend.select_candidate([device])
        self.assertTrue(result["connected"])
        self.assertTrue(result["controllable"])
        self.assertEqual(result["transport"], "bluetooth")
        self.assertEqual(result["status"], "ready")

    def test_bluetooth_without_permission_is_flagged(self):
        device = make_device(
            backend.VID_SONIX, backend.PID_BLUETOOTH, name="AK820 MAX-1",
            collections=STANDARD_BT_COLLECTIONS, writable=False,
        )
        result = backend.select_candidate([device])
        self.assertTrue(result["connected"])
        self.assertFalse(result["controllable"])
        self.assertEqual(result["status"], "needs-permission")

    def test_receiver_prefers_highest_interface(self):
        devices = [
            make_device(backend.VID_RECEIVER, backend.PID_RECEIVER,
                        name="Receiver", interface=0),
            make_device(backend.VID_RECEIVER, backend.PID_RECEIVER,
                        name="Receiver", interface=2),
            make_device(backend.VID_RECEIVER, backend.PID_RECEIVER,
                        name="Receiver", interface=1),
        ]
        result = backend.select_candidate(devices)
        self.assertTrue(result["controllable"])
        self.assertEqual(result["transport"], "2.4g")
        self.assertEqual(result["device"]["interface"], 2)

    def test_wired_vendor_interface_wins_over_wireless(self):
        wired = make_device(
            backend.VID_SONIX, backend.PID_WIRED, name="AK820 MAX",
            interface=3, collections=VENDOR_COLLECTION,
        )
        bluetooth = make_device(
            backend.VID_SONIX, backend.PID_BLUETOOTH, name="AK820 MAX-1",
            collections=STANDARD_BT_COLLECTIONS,
        )
        result = backend.select_candidate([bluetooth, wired])
        self.assertTrue(result["controllable"])
        self.assertEqual(result["transport"], "wired")
        self.assertIs(result["device"], wired)

    def test_unrelated_devices_are_ignored(self):
        stray = make_device(0x09DA, 0x0025, name="A4tech", interface=0,
                            collections=((0x0001, 0x0006),))
        result = backend.select_candidate([stray])
        self.assertFalse(result["connected"])
        self.assertIsNone(result["device"])


if __name__ == "__main__":
    unittest.main()
