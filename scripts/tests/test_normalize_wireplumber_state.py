"""WirePlumber stream properties normalization tests."""

import importlib.util
import unittest
from pathlib import Path

SCRIPT = Path(__file__).resolve().parents[1] / "normalize_wireplumber_state.py"
spec = importlib.util.spec_from_file_location("normalize_wireplumber_state", SCRIPT)
assert spec is not None and spec.loader is not None
normalizer = importlib.util.module_from_spec(spec)
spec.loader.exec_module(normalizer)


class NormalizeWirePlumberStateTests(unittest.TestCase):
    def test_ordering_does_not_change_canonical_content(self):
        first = """[stream-properties]
Output/Audio:application.name:Example={"volume":1.000000, "mute":false}
Input/Audio:application.name:Example={"channelVolumes":[1.000000, 0.500000], "mute":false}
"""
        second = """[stream-properties]
Input/Audio:application.name:Example={"mute":false, "channelVolumes":[1.000000, 0.500000]}
Output/Audio:application.name:Example={"mute":false, "volume":1.000000}
"""

        expected = """[stream-properties]
Input/Audio:application.name:Example={"channelVolumes":[1.000000, 0.500000], "mute":false}
Output/Audio:application.name:Example={"mute":false, "volume":1.000000}
"""

        self.assertEqual(normalizer.normalize_stream_properties(first), expected)
        self.assertEqual(normalizer.normalize_stream_properties(second), expected)

    def test_meaningful_changes_remain_visible(self):
        full_volume = """[stream-properties]
Output/Audio:application.name:Example={"mute":false, "volume":1.000000}
"""
        half_volume = """[stream-properties]
Output/Audio:application.name:Example={"volume":0.500000, "mute":false}
"""

        self.assertNotEqual(
            normalizer.normalize_stream_properties(full_volume),
            normalizer.normalize_stream_properties(half_volume),
        )

    def test_malformed_content_is_rejected(self):
        with self.assertRaisesRegex(ValueError, "expected .* header"):
            normalizer.normalize_stream_properties("not WirePlumber state\n")


if __name__ == "__main__":
    unittest.main()
