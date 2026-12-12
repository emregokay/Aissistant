# Example: the probe test harness

Runs a probe for real with stub commands on `PATH` and a sample `/proc`. Rules: [development/testing.md](development/testing.md). Passes against [examples/probe-skeleton.md](examples/probe-skeleton.md) with pytest, on macOS and under Debian's tools.

`tests/test_probe_behaviour.py`:

```python
"""Probes run for real in a sham environment: stub commands on PATH, a sample /proc.

Nothing reaches a server or this machine's own state. The output goes through the same
parser the consumer uses, so the script and its reader are tested as one contract.
"""
from __future__ import annotations

import shutil
import stat
import subprocess
from pathlib import Path
from typing import Dict, List, Optional, Tuple

import pytest

REPO = Path(__file__).resolve().parent.parent
FAST = REPO / "scripts" / "probe" / "system-fast.sh"
# Real tools the sham PATH allows. Adding one admits that the script assumes it.
REAL_TOOLS = ("awk", "tr", "date", "hostname", "id", "sh")

TIMEOUT_STUB = '#!/bin/sh\nshift\nexec "$@"\n'
# 37800000000 / (37800000000 + 4200000000) = 90.0; the percent column is ignored on purpose.
DF_STUB = """#!/bin/sh
printf 'Filesystem 1B-blocks Used Available Capacity Mounted on\\n'
printf '/dev/sda1 42000000000 37800000000 4200000000 77%% /\\n'
"""
# Answers like the real one: a meaningful word with a failing exit code.
SYSTEMCTL_STUB = """#!/bin/sh
case "$1" in
  is-active)
    if [ "$3" = "nginx" ]; then printf 'inactive\\n'; exit 3; fi
    if [ "$3" = "ghost" ]; then printf 'inactive\\n'; exit 3; fi
    printf 'active\\n'
    ;;
  show)
    if [ "$2" = "ghost" ]; then printf 'not-found\\n'; else printf 'loaded\\n'; fi
    ;;
esac
"""


def parse_kv(text: str) -> Tuple[Dict[str, List[str]], bool]:
    fields: Dict[str, List[str]] = {}
    started = ended = False
    for line in text.splitlines():
        if line == "result=begin":
            started = True
        elif line == "result=end":
            ended = True
            break
        elif started and "=" in line:
            key, _, value = line.partition("=")
            fields.setdefault(key, []).append(value)
    return fields, started and ended


def make_bin(tmp: Path, stubs: Dict[str, str]) -> Path:
    bindir = tmp / "bin"
    bindir.mkdir(exist_ok=True)
    for name, body in stubs.items():
        target = bindir / name
        target.write_text(body, encoding="utf-8")
        target.chmod(target.stat().st_mode | stat.S_IXUSR)
    for tool in REAL_TOOLS:
        real = shutil.which(tool)
        assert real, tool
        if not (bindir / tool).exists():
            (bindir / tool).symlink_to(real)
    return bindir


def make_proc(tmp: Path, meminfo: Optional[str] = None) -> Path:
    proc = tmp / "proc"
    proc.mkdir(exist_ok=True)
    (proc / "uptime").write_text("864000.12 3456789.00\n", encoding="utf-8")
    (proc / "meminfo").write_text(
        meminfo or "MemTotal: 8000000 kB\nMemFree: 500000 kB\nMemAvailable: 2000000 kB\n", encoding="utf-8")
    return proc


def run(bindir: Path, proc: Path, *args: str) -> subprocess.CompletedProcess:
    bash = shutil.which("bash")
    assert bash
    env = {"PATH": str(bindir), "HOME": str(bindir.parent), "PROBE_PROC_DIR": str(proc)}
    return subprocess.run([bash, str(FAST), *args], capture_output=True, text=True, timeout=60, env=env, check=False)


FULL = {"timeout": TIMEOUT_STUB, "df": DF_STUB, "systemctl": SYSTEMCTL_STUB}


def test_full_output(tmp_path: Path) -> None:
    done = run(make_bin(tmp_path, FULL), make_proc(tmp_path), "units=ssh:nginx:ghost")
    assert done.returncode == 0, done.stderr
    fields, complete = parse_kv(done.stdout)
    assert complete
    assert fields["disk.max_used_pct"] == ["90.0"], "the rate is computed here, not read from the column"
    assert fields["memory.used_pct"] == ["75.0"], "MemAvailable, not MemFree"
    assert fields["service"] == ["ssh|active|loaded", "nginx|inactive|loaded", "ghost|inactive|not-found"]


def test_rounding_keeps_the_tenth(tmp_path: Path) -> None:
    df = DF_STUB.replace("37800000000", "896").replace("4200000000", "104").replace("42000000000", "1000")
    done = run(make_bin(tmp_path, {**FULL, "df": df}), make_proc(tmp_path))
    fields, _ = parse_kv(done.stdout)
    assert fields["disk.max_used_pct"] == ["89.6"], "cutting to 89 silences a threshold of 90"


def test_bare_machine_reports_instead_of_inventing(tmp_path: Path) -> None:
    done = run(make_bin(tmp_path, {"timeout": TIMEOUT_STUB}), tmp_path / "no-proc")
    assert done.returncode == 0, done.stderr
    fields, complete = parse_kv(done.stdout)
    assert complete
    assert fields["uptime.status"] == ["unavailable"]
    assert fields["memory.used_pct"] == ["NA"]
    assert fields["disk.status"] == ["unavailable"]
    assert fields["systemd.status"] == ["unavailable"]


def test_no_timeout_binary_means_no_call(tmp_path: Path) -> None:
    calls = tmp_path / "called"
    df = f"#!/bin/sh\nprintf x > {calls}\n"
    done = run(make_bin(tmp_path, {"df": df}), make_proc(tmp_path))
    fields, complete = parse_kv(done.stdout)
    assert complete and fields["host.timeout_wrapper"] == ["missing"]
    assert fields["disk.status"] == ["unavailable"]
    assert not calls.exists(), "an unbounded call was made"


def test_wildcard_unit_stays_a_word(tmp_path: Path) -> None:
    """Refused by the value rule. Without `set -f` it would also expand to file names."""
    done = run(make_bin(tmp_path, FULL), make_proc(tmp_path), "units=*")
    fields, complete = parse_kv(done.stdout)
    assert complete and fields["probe.state"] == ["rejected"]
    assert "service" not in fields


@pytest.mark.parametrize("arg", ["units=--host=other", "units=a:--host=other", "units=a b", "units=../x", "bogus=1", "units="])
def test_rejected_argument_measures_nothing(tmp_path: Path, arg: str) -> None:
    done = run(make_bin(tmp_path, FULL), make_proc(tmp_path), arg)
    fields, complete = parse_kv(done.stdout)
    assert complete and fields["probe.state"] == ["rejected"]
    assert "disk.max_used_pct" not in fields and "service" not in fields


def test_a_name_cannot_forge_a_row(tmp_path: Path) -> None:
    df = "#!/bin/sh\nprintf 'Filesystem b u a c m\\n/dev/x|y 10 5 5 50%% /mnt|z\\n'\n"
    done = run(make_bin(tmp_path, {**FULL, "df": df}), make_proc(tmp_path))
    fields, _ = parse_kv(done.stdout)
    assert fields["disk"] == ["/mnt z|/dev/x y|10|5|5|50.0"]


def test_truncated_output_is_not_complete() -> None:
    _, complete = parse_kv("result=begin\ndisk.max_used_pct=10.0\n")
    assert complete is False
```

To test a daemon's socket check, bind a real unix socket under `/tmp`, because a pytest temp path can exceed the 104 bytes macOS allows for `sun_path`:

```python
home = Path(tempfile.mkdtemp(prefix="agentpm2", dir="/tmp"))
sock = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
sock.bind(str(home / "pub.sock"))
```

A stub that fails if it is called proves a call was not made: `"pm2": "#!/bin/sh\nexit 9\n"` with the socket absent must print `daemon_not_running`.
