#!/usr/bin/env python3
"""Build and ad-hoc sign the app; does not install or restart anything."""
from pathlib import Path
import shutil
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parent
APP = ROOT / "Pluto Launcher.app"


def build():
    # Compile in a fresh directory, so failed builds leave the previous app intact.
    with tempfile.TemporaryDirectory(prefix="pluto-launcher-build-") as temporary:
        stage = Path(temporary) / APP.name
        contents = stage / "Contents"
        (contents / "MacOS").mkdir(parents=True)
        (contents / "Resources").mkdir()
        for source in (ROOT / "Resources").iterdir():
            target = contents / "Info.plist" if source.name == "Info.plist" else contents / "Resources" / source.name
            shutil.copy2(source, target)
        shutil.copy2(ROOT / "LICENSE", contents / "Resources" / "Launcher-LICENSE.txt")
        binaries = []
        for architecture in ("arm64", "x86_64"):
            binary = Path(temporary) / ("PlutoLauncher-" + architecture)
            subprocess.run([
                "xcrun", "swiftc", "-target", architecture + "-apple-macosx12.0",
                "-module-cache-path", str(Path(temporary) / "module-cache"),
                *[str(path.relative_to(ROOT)) for path in sorted((ROOT / "Sources").glob("*.swift"))],
                "-o", str(binary),
            ], check=True, cwd=ROOT)
            binaries.append(str(binary))
        subprocess.run(["lipo", "-create", *binaries, "-output",
                        str(contents / "MacOS" / "PlutoLauncher")], check=True)
        subprocess.run(["plutil", "-lint", str(contents / "Info.plist")], check=True)
        subprocess.run(["codesign", "--force", "--sign", "-", str(stage)], check=True)
        subprocess.run(["codesign", "--verify", "--deep", "--strict", str(stage)], check=True)
        if APP.exists():
            shutil.rmtree(APP)
        shutil.copytree(stage, APP)
    print(f"Built {APP}")


if __name__ == "__main__":
    build()
