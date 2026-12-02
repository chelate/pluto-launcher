#!/usr/bin/env python3
"""Package the built app and colleague-facing instructions as a macOS ZIP."""
from pathlib import Path
import plistlib
import shutil
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parent
APP = ROOT / "Pluto Launcher.app"
with (APP / "Contents/Info.plist").open("rb") as handle:
    version = plistlib.load(handle)["CFBundleShortVersionString"]
subprocess.run(["codesign", "--verify", "--deep", "--strict", str(APP)], check=True)
destination = ROOT / "dist" / f"Pluto-Launcher-{version}-macOS-universal.zip"
destination.parent.mkdir(exist_ok=True)
with tempfile.TemporaryDirectory(prefix="pluto-package-") as temporary:
    folder = Path(temporary) / "Pluto Launcher"
    folder.mkdir()
    shutil.copytree(APP, folder / APP.name)
    shutil.copy2(ROOT / "Getting Started.txt", folder)
    shutil.copy2(ROOT / "LICENSE", folder / "LICENSE")
    subprocess.run(["ditto", "-c", "-k", "--norsrc", "--noextattr", "--keepParent",
                    str(folder), str(destination)], check=True)
print(destination)
