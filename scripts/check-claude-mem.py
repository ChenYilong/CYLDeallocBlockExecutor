#!/usr/bin/env python3
"""Default claude-mem check (read-only). Rules: docs/instructions/memory.md.

Run: python3 -I scripts/check-claude-mem.py   (Windows: py -3 -I scripts\\check-claude-mem.py)

It never prints the device name, the device ID, the host name, a path or a token: this
repository is public and its output gets pasted into the task log. It changes nothing.
Exit code: 0 when every check passes (warnings allowed), 1 when one fails.
"""
import json
import os
import shutil
import socket
import sys
import time
import urllib.request

DATA_DIR = os.environ.get("CLAUDE_MEM_DATA_DIR") or os.path.join(os.path.expanduser("~"), ".claude-mem")
SETTINGS = os.path.join(DATA_DIR, "settings.json")
results = []
DEVICE_NAME = "device name"


def report(level, name, detail):
    results.append(level)
    print(f"{level:4}  {name}: {detail}")


def printable_ascii(text):
    return all(0x20 <= ord(c) <= 0x7E for c in text)


def get_json(port, path):
    with urllib.request.urlopen(f"http://127.0.0.1:{port}{path}", timeout=15) as response:
        return json.load(response)


try:
    with open(SETTINGS, encoding="utf-8") as f:
        settings = json.load(f)
except (OSError, ValueError) as error:
    report("FAIL", "settings", f"cannot read settings.json ({type(error).__name__})")
    sys.exit(1)

port = settings.get("CLAUDE_MEM_WORKER_PORT") or "37777"

# 1. Worker health.
try:
    health = get_json(port, "/api/health")
    ok = health.get("status") == "ok" and health.get("initialized") is True
    report("PASS" if ok else "FAIL", "worker", f"status={health.get('status')} initialized={health.get('initialized')} version={health.get('version')}")
except Exception as error:  # noqa: BLE001 - any failure means unreachable
    report("FAIL", "worker", f"unreachable ({type(error).__name__}); see docs/instructions/memory.md, section 3")

# 2. Cloud sync: no last error, and the queue drains between two reads.
if settings.get("CLAUDE_MEM_CLOUD_SYNC_DEVICE_ID") or settings.get("CLAUDE_MEM_CLOUD_SYNC_DEVICE_NAME"):
    try:
        first = get_json(port, "/api/sync/status")
        error = first.get("lastError")
        if error:
            # The message can quote the device name, so print only its kind.
            kind = "X-Device-Name header" if "X-Device-Name" in error else error.split(":")[0][:60]
            report("FAIL", "sync", f"lastError present ({kind})")
        else:
            total = lambda status: sum(v for v in (status.get("pending") or {}).values() if isinstance(v, int))
            before = total(first)
            time.sleep(20)
            after = total(get_json(port, "/api/sync/status"))
            level = "PASS" if before == 0 or after < before else "WARN"
            report(level, "sync", f"lastError=none pending {before} -> {after} in 20 s")
    except Exception as error:  # noqa: BLE001
        report("FAIL", "sync", f"status unreachable ({type(error).__name__})")
else:
    report("PASS", "sync", "cloud sync not configured")

# 3. The device name must be printable ASCII (HTTP header values; the 2026-12-09 fix).
name = settings.get("CLAUDE_MEM_CLOUD_SYNC_DEVICE_NAME")
if name is None:
    report("PASS", DEVICE_NAME, "not set")
elif printable_ascii(name):
    report("PASS", DEVICE_NAME, f"printable ASCII ({len(name)} characters)")
else:
    report("FAIL", DEVICE_NAME, "contains characters outside printable ASCII; fix: docs/instructions/memory.md, section 4")

# 4. The device ID is set. Never change, delete or print it.
device_id = settings.get("CLAUDE_MEM_CLOUD_SYNC_DEVICE_ID")
report("PASS" if device_id or not name else "WARN", "device ID", "set (not printed)" if device_id else "not set")

# 5. The host name: a reinstall or a new sync login writes it into the device name again.
host = socket.gethostname()
report("PASS" if printable_ascii(host) else "WARN", "host name",
       "printable ASCII" if printable_ascii(host) else "not ASCII: a reinstall or re-login restores a bad device name")

# 6. Bun, which a hook needs to start the worker again.
bun = shutil.which("bun") or next((p for p in (os.path.join(os.path.expanduser("~"), ".bun", "bin", "bun"),) if os.path.exists(p)), None)
bun_setting = any(k in settings for k in ("BUN", "BUN_PATH", "BUN_INSTALL"))
if bun:
    bun_detail = "found"
elif bun_setting:
    bun_detail = "set in settings"
else:
    bun_detail = "not on PATH: a dead worker cannot be started again by a hook"
report("PASS" if bun or bun_setting else "WARN", "bun", bun_detail)

sys.exit(1 if "FAIL" in results else 0)
