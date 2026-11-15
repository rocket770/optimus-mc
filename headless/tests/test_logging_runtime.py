"""Logging selection and configuration contracts; no network or game process."""

import json
import os
import sys
import tempfile
import unittest
import xml.etree.ElementTree as ET
from pathlib import Path
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

from optimus_headless.logging_runtime import LoggingRuntime, prepare_logging
from optimus_headless.profile import launch_arguments


class LoggingRuntimeTests(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory(prefix="optimus logging ")
        self.addCleanup(self.temporary.cleanup)
        self.root = Path(self.temporary.name)
        self.package = Path(__file__).resolve().parents[1]

    def test_logging_is_selected_before_legacy_application_libraries(self):
        libraries = (self.root / "api.jar", self.root / "core.jar")
        runtime = LoggingRuntime("2.25.5", libraries, self.root / "config.xml")
        options = runtime.jvm_options()
        self.assertIn('"-Xbootclasspath/a:' + os.pathsep.join(path.as_posix() for path in libraries) + '"', options)
        self.assertIn("-Doptimus.log4j.version=2.25.5", options)
        self.assertIn("-Dlog4j2.enableJndiLookup=false", options)
        self.assertIn("-Dhmc.adventure.enabled=false", options)
        self.assertNotIn("-Dhmc.adventure.output.throwables=false", options)
        command = launch_arguments("forge", 1024, jvm_options=options)
        self.assertTrue(any("-Xbootclasspath/a:" in argument for argument in command))

    def test_ambiguous_boot_classpath_is_rejected(self):
        runtime = LoggingRuntime("2.25.5", (self.root / ('bad' + os.pathsep + 'path.jar'),), self.root / "config.xml")
        with self.assertRaisesRegex(ValueError, "classpath separators"):
            runtime.jvm_options()

    def test_provisioning_pins_both_logging_libraries_and_manages_only_its_config(self):
        manifest = json.loads((self.package / "dependencies.json").read_text())["logging"]
        self.assertEqual("2.25.5", manifest["version"])
        self.assertEqual({"log4j-api-2.25.5.jar", "log4j-core-2.25.5.jar"},
                         {artifact["name"] for artifact in manifest["libraries"]})
        personal = self.root / "log4j2.xml"
        personal.write_bytes(b"personal configuration")
        with patch("optimus_headless.logging_runtime.provision", side_effect=lambda artifact, path: path) as provision:
            runtime = prepare_logging(self.root, manifest, self.package / "resources/log4j2.xml")
        self.assertEqual(2, provision.call_count)
        self.assertEqual(b"personal configuration", personal.read_bytes())
        self.assertEqual((self.package / "resources/log4j2.xml").read_bytes(), runtime.configuration.read_bytes())
        for artifact in manifest["libraries"]:
            self.assertTrue(artifact["url"].startswith("https://repo.maven.apache.org/"))
            self.assertRegex(artifact["sha256"], r"^[0-9a-f]{64}$")

    def test_configuration_preserves_error_visibility_without_message_lookups(self):
        root = ET.parse(self.package / "resources/log4j2.xml").getroot()
        self.assertEqual("info", root.find("./Loggers/Root").get("level"))
        for layout in root.findall(".//PatternLayout"):
            self.assertIn("%msg{nolookups}", layout.get("pattern"))
        self.assertFalse(root.findall(".//Filters"))
        self.assertIsNotNone(root.find(".//SizeBasedTriggeringPolicy"))


if __name__ == "__main__":
    unittest.main()