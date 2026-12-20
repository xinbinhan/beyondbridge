import importlib.util
from pathlib import Path
import struct
import unittest

spec = importlib.util.spec_from_file_location("deployment", Path(__file__).with_name("verify-macos-deployment-target.py"))
deployment = importlib.util.module_from_spec(spec)
spec.loader.exec_module(deployment)

def binary(minimum, legacy=False, cpu=0x1000007):
    command = struct.pack("<IIII", 0x24, 16, minimum, 0x1A0500) if legacy else struct.pack("<IIIIII", 0x32, 24, 1, minimum, 0x1A0500, 0)
    return struct.pack("<IIIIIIII", 0xfeedfacf, cpu, 3, 2, 1, len(command), 0, 0) + command

class DeploymentTests(unittest.TestCase):
    def test_runtime_minimum_is_independent_of_new_sdk(self):
        self.assertEqual(deployment.macho_minimum(binary(0x0D0000), "amd64"), (13, 0, 0))
    def test_detects_actual_26_requirement(self):
        self.assertGreater(deployment.macho_minimum(binary(0x1A0000), "amd64"), (13, 0, 0))
    def test_legacy_go_service_minimum(self):
        self.assertEqual(deployment.macho_minimum(binary(0x0C0000, True), "amd64"), (12, 0, 0))
    def test_rejects_wrong_arch_and_truncation(self):
        for data in (binary(0x0D0000, cpu=0x100000c), binary(0x0D0000)[:-1], b""):
            with self.assertRaises(ValueError): deployment.macho_minimum(data, "amd64")

if __name__ == "__main__": unittest.main()
