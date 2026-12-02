"""Exercise first-run setup and an offline relaunch in an isolated app environment."""
import base64
import os
from pathlib import Path
import queue
import shutil
import subprocess
import tempfile
import threading
import time
import urllib.request

ROOT = Path(__file__).resolve().parent.parent
JULIA = shutil.which('julia') or str(Path.home() / '.juliaup/bin/julia')


def launch(support, offline=False, depot=None):
    environment = dict(os.environ, JULIA_PROJECT='@stdlib', JULIA_LOAD_PATH='@:@stdlib')
    if offline:
        environment['JULIA_PKG_OFFLINE'] = 'true'
    if depot:
        environment['JULIA_DEPOT_PATH'] = str(depot)
        environment['JULIA_PKG_PRECOMPILE_AUTO'] = '0'
    process = subprocess.Popen(
        [JULIA, '--startup-file=no', '--history-file=no', str(ROOT / 'Resources/bootstrap.jl'), str(support)],
        stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
        text=True, bufsize=1, env=environment,
    )
    messages = queue.Queue()
    logs = []

    def read():
        for line in process.stdout:
            logs.append(line)
            if line.startswith('PLUTO_'):
                messages.put(line.rstrip())

    threading.Thread(target=read, daemon=True).start()
    try:
        deadline = time.monotonic() + 600
        stages = []
        while time.monotonic() < deadline:
            try:
                line = messages.get(timeout=1)
            except queue.Empty:
                if process.poll() is not None:
                    raise RuntimeError(''.join(logs[-25:]))
                continue
            if line.startswith('PLUTO_SETUP='):
                stage = base64.b64decode(line.split('=', 1)[1]).decode()
                stages.append(stage)
                print(stage, flush=True)
            if line.startswith('PLUTO_READY='):
                url = line.split('=', 1)[1]
                assert urllib.request.urlopen(url, timeout=20).status == 200
                break
        else:
            raise TimeoutError('Setup timed out\n' + ''.join(logs[-20:]))
        process.stdin.close()
        process.wait(timeout=45)
        assert process.returncode == 0
        return stages
    finally:
        if process.poll() is None:
            process.terminate()
            try:
                process.wait(timeout=15)
            except subprocess.TimeoutExpired:
                process.kill()
                process.wait()


with tempfile.TemporaryDirectory(prefix='Pluto setup æ ') as folder:
    root = Path(folder)
    # Set PLUTO_TEST_CLEAN_DEPOT=1 to also download all packages into a fresh depot.
    depot = root / 'depot' if os.environ.get('PLUTO_TEST_CLEAN_DEPOT') else None
    support = root / 'Application Support'
    first = launch(support, depot=depot)
    assert 'Setting up Pluto…' in first
    manifest = next(support.glob('environments/*/Manifest.toml'))
    project = manifest.with_name('Project.toml')
    assert 'Pluto = "=1.0.3"' in project.read_text()
    original = manifest.read_bytes()
    second = launch(support, offline=True, depot=depot)
    assert 'Preparing Pluto…' in second
    assert original == manifest.read_bytes()
    print('PASS: fresh dedicated environment, pinned Pluto, authenticated server, offline relaunch, unchanged manifest')
