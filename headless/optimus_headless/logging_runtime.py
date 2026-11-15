"""Provision and select the verified Java 8 logging runtime before Minecraft starts."""

import os
from dataclasses import dataclass
from pathlib import Path

from .artifacts import provision


@dataclass(frozen=True)
class LoggingRuntime:
    version: str
    libraries: tuple[Path, ...]
    configuration: Path

    def jvm_options(self) -> list[str]:
        paths = [library.as_posix() for library in self.libraries]
        if any(os.pathsep in path or '"' in path or "\n" in path or "\r" in path for path in paths):
            raise ValueError("Logging runtime paths cannot contain classpath separators, quotes or newlines.")
        # Java 8 parent-first loading prevents Forge/LaunchWrapper's old Log4j
        # copies from winning class resolution. Quotes belong to HMC's JVM parser.
        boot_path = os.pathsep.join(paths)
        return [
            f'"-Xbootclasspath/a:{boot_path}"',
            f"-Dlog4j.configurationFile={self.configuration.as_uri()}",
            f"-Doptimus.log4j.version={self.version}",
            "-Dlog4j2.enableJndiLookup=false",
            "-Dlog4j2.enableJndiJdbc=false",
            "-Dlog4j2.formatMsgNoLookups=true",
            "-Dhmc.adventure.enabled=false",
            "-Dhmc.log4jappender.ansi=false",
        ]


def prepare_logging(root: Path, manifest: dict, configuration: Path) -> LoggingRuntime:
    directory = root / "tools" / "logging"
    directory.mkdir(parents=True, exist_ok=True)
    libraries = tuple(provision(artifact, directory / artifact["name"])
                      for artifact in manifest["libraries"])
    managed_configuration = directory / "log4j2.xml"
    managed_configuration.write_bytes(configuration.read_bytes())
    return LoggingRuntime(manifest["version"], libraries, managed_configuration)