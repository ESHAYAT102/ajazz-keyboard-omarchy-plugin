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


if __name__ == "__main__":
    unittest.main()
