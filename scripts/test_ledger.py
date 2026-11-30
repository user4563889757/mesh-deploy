"""Unit tests for the ledger's env and auth helpers. Stdlib only."""

import base64
import os
import tempfile
import unittest
from unittest import mock

import ledger


class EnvFileTests(unittest.TestCase):
    def test_reads_values_and_skips_noise(self) -> None:
        text = "\n# comment\nCLUSTER_USER=mesh\nCLUSTER_PASSWORD='quoted value'\n\nbroken\n"
        self.assertEqual(
            ledger.parse_env_file(text),
            {"CLUSTER_USER": "mesh", "CLUSTER_PASSWORD": "quoted value"},
        )

    def test_load_env_does_not_override_the_process(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            path = os.path.join(tmp, ".env")
            with open(path, "w", encoding="utf-8") as fh:
                fh.write("CLUSTER_USER=from-file\n")
            os.environ["CLUSTER_USER"] = "from-process"
            try:
                ledger.load_env(path)
                self.assertEqual(os.environ["CLUSTER_USER"], "from-process")
            finally:
                del os.environ["CLUSTER_USER"]


class AuthTests(unittest.TestCase):
    def setUp(self) -> None:
        self.addCleanup(os.environ.pop, "CLUSTER_USER", None)
        self.addCleanup(os.environ.pop, "CLUSTER_PASSWORD", None)

    def test_basic_auth_header_from_env(self) -> None:
        os.environ["CLUSTER_USER"] = "mesh"
        os.environ["CLUSTER_PASSWORD"] = "not-a-real-secret"
        expected = "Basic " + base64.b64encode(b"mesh:not-a-real-secret").decode()
        self.assertEqual(ledger.auth_header()["Authorization"], expected)

    def test_no_header_without_credentials(self) -> None:
        os.environ.pop("CLUSTER_USER", None)
        os.environ.pop("CLUSTER_PASSWORD", None)
        self.assertEqual(ledger.auth_header(), {})

    def test_requests_carry_the_header(self) -> None:
        os.environ["CLUSTER_USER"] = "mesh"
        os.environ["CLUSTER_PASSWORD"] = "not-a-real-secret"
        with mock.patch("ledger.urllib.request.urlopen") as fake:
            ledger.open_url("http://127.0.0.1:9094/pins")
            request = fake.call_args[0][0]
            self.assertTrue(request.get_header("Authorization").startswith("Basic "))


if __name__ == "__main__":
    unittest.main()
