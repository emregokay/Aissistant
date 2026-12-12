# Example: the safety scanner

The read-only contract as a test. Rules and reasons: [development/safety-scanner.md](development/safety-scanner.md). Passes against [examples/probe-skeleton.md](examples/probe-skeleton.md); each caught and quiet sample ran.

`tests/test_script_safety.py`:

```python
"""The read-only contract of scripts/probe, enforced: a destructive pattern turns CI red.

The scan covers comments on purpose: a commented-out command revives the day someone
deletes a '#'. So the scripts' comments avoid these words too.
"""
from __future__ import annotations

import re
import shutil
import subprocess
from pathlib import Path
from typing import Dict, List, Tuple

import pytest

REPO = Path(__file__).resolve().parent.parent
PROBES = REPO / "scripts" / "probe"
# The agent loop, the runner, the hook and the workstation's tools may write: they get the
# argv and forbidden-target checks only. A shell file anywhere else fails the suite.
OTHER_SHELL = [REPO / "agent", REPO / "runner", REPO / "tools"]
READ_ONLY_BANNER = "READ-ONLY"
# Names this estate must never touch, one per line. Kept out of git when they are real.
FORBIDDEN_TARGETS_FILE = REPO / "tests" / "forbidden-targets.local"

PATTERNS: Tuple[Tuple[str, str], ...] = (
    ("rm", r"\brm\b"), ("mv", r"\bmv\b"), ("cp", r"\bcp\b"), ("dd", r"\bdd\b"),
    ("unlink", r"\bunlink\b"), ("shred", r"\bshred\b"), ("mkfs", r"\bmkfs(\.\w+)?\b"),
    ("truncate", r"\btruncate\b"), ("tee", r"\btee\b"),
    ("chmod", r"\bchmod\b"), ("chown", r"\bchown\b"), ("chgrp", r"\bchgrp\b"),
    ("symlink", r"\bln\s+-s"), ("mkdir", r"\bmkdir\b"), ("touch", r"\btouch\b"), ("rmdir", r"\brmdir\b"),
    ("mount", r"\b(mount|umount|swapon|swapoff)\b"),
    ("systemctl_write", r"\bsystemctl\s+(--\S+\s+)*(start|stop|restart|reload|try-restart|enable|disable|mask|"
                        r"unmask|edit|kill|daemon-reload|daemon-reexec|set-property|reboot|isolate)\b"),
    ("systemd_run", r"\bsystemd-run\b"),
    ("pm2_write", r"\bpm2\s+(start|stop|restart|reload|delete|del|kill|save|resurrect|flush|update|startup|"
                  r"unstartup|scale|set|unset|install|deploy)\b"),
    ("dpkg_write", r"\bdpkg\s+(-i\b|--install|-r\b|--remove|-P\b|--purge)"),
    ("docker_write", r"\bdocker\s+(-\S+\s+)*(run|rm|rmi|stop|kill|start|restart|exec|create|build|pull|push|prune|"
                     r"cp|commit|login|logout|update|rename|compose|swarm)\b"),
    ("docker_prune", r"\bdocker\s+\w+\s+prune\b"),
    ("signal", r"\b(kill|pkill|killall)\b"),
    ("firewall", r"\b(iptables|ip6tables|nft|nftables)\b"),
    ("ufw_write", r"\bufw\s+(allow|deny|reject|limit|delete|enable|disable|reset|default|logging|insert|route)\b"),
    ("certbot", r"\bcertbot\b(?![.\-])"),
    ("crontab", r"(?<!/etc/)(?<!cron/)\bcrontab\b"),
    ("account", r"\b(useradd|userdel|usermod|groupadd|groupdel|adduser|deluser|passwd|chpasswd|gpasswd)\b"),
    ("git_write", r"\bgit\s+(push|reset|checkout|pull|fetch|clean|merge|rebase|commit|clone|apply|am|stash|"
                  r"switch|restore)\b"),
    ("sed_inplace", r"\bsed\b[^|;&\n]*\s-i\b"),
    ("network", r"\b(curl|wget|scp|rsync|sftp|ftp|nc|ncat|socat)\b"),
    ("eval", r"\beval\b"), ("nohup", r"\bnohup\b"), ("background", r"(?<![&>|])&[ \t]*$"),
    ("openssl_write", r"\bopenssl\b[^\n]*\s-out\b"),
    ("power", r"\breboot\s+(-\S+|now)\b|\b(shutdown|poweroff|halt)\b"),
    ("sudo", r"\bsudo\b"), ("apt_key", r"\bapt-key\b"), ("tempfile", r"\bmktemp\b"),
)
ALLOWED_REDIRECTS = (r"\d?>\s*/dev/null", r"\d?>&\d")
APT_WRITE = re.compile(r"\b(apt|apt-get|aptitude)\b[^\n]*?\b(install|remove|purge|upgrade|dist-upgrade|"
                       r"full-upgrade|autoremove|autoclean|clean)\b")
APT_SIMULATE = re.compile(r"(^|\s)(-s\b|--simulate\b|--dry-run\b|--just-print\b)")
KEYGEN = re.compile(r"\bssh-keygen\b")
KEYGEN_OK = re.compile(r"\bssh-keygen\b[^\n]*(-l|--list)|(command\s+-v|\bhave)\s+ssh-keygen\b")
PS_ARGV = re.compile(r"\bps\b[^\n]*(-e?o|--format)[^\n]*\b(args|cmd|command)\b")
PROC_CMDLINE = re.compile(r"/proc/[^\s\"']*/(cmdline|environ)")


def strip_redirects(line: str) -> str:
    for pattern in ALLOWED_REDIRECTS:
        line = re.sub(pattern, " ", line)
    return line


def find_destructive(text: str) -> Dict[str, List[str]]:
    hits: Dict[str, List[str]] = {}
    for line in text.splitlines():
        for name, pattern in PATTERNS:
            if re.search(pattern, line):
                hits.setdefault(name, []).append(line.strip())
        if ">" in strip_redirects(line):
            hits.setdefault("file_redirect", []).append(line.strip())
        if APT_WRITE.search(line) and not APT_SIMULATE.search(line):
            hits.setdefault("apt_write", []).append(line.strip())
        if KEYGEN.search(line) and not KEYGEN_OK.search(line):
            hits.setdefault("keygen_write", []).append(line.strip())
    return hits


def probes() -> List[Path]:
    return sorted(PROBES.glob("*.sh"))


def all_shell() -> List[Path]:
    return probes() + sorted(p for root in OTHER_SHELL for p in root.rglob("*.sh"))


def rel(path: Path) -> str:
    return str(path.relative_to(REPO))


def test_every_shell_file_is_in_a_known_tree() -> None:
    known = set(all_shell())
    strays = [p for p in REPO.rglob("*.sh") if p not in known and "tests" not in p.parts]
    assert not strays, f"a script nobody scans: {[rel(p) for p in strays]}"


def test_catalog_is_flat_and_not_empty() -> None:
    assert probes(), "no probe found: a scanner that scans nothing stays green forever"
    assert not [p for p in PROBES.rglob("*") if p.is_dir()], "the catalog has no subdirectories"
    assert not [p for p in PROBES.rglob("*") if p.is_file() and p.suffix != ".sh"]


@pytest.mark.parametrize("path", probes(), ids=rel)
def test_no_destructive_pattern(path: Path) -> None:
    hits = find_destructive(path.read_text(encoding="utf-8"))
    assert not hits, f"{rel(path)}: " + "; ".join(f"{k}: {v[0]!r}" for k, v in sorted(hits.items()))


@pytest.mark.parametrize("path", probes(), ids=rel)
def test_script_standard(path: Path) -> None:
    text = path.read_text(encoding="utf-8")
    lines = text.splitlines()
    assert lines[0].startswith("#!") and "bash" in lines[0]
    assert "set -euo pipefail" in text
    assert "LC_ALL" in text
    assert READ_ONLY_BANNER in "\n".join(lines[:40])
    assert "result=begin" in text and "result=end" in text
    assert "timeout " in text, "every external call has a ceiling"


@pytest.mark.parametrize("path", all_shell(), ids=rel)
def test_no_argv_harvest(path: Path) -> None:
    text = path.read_text(encoding="utf-8")
    assert not PS_ARGV.search(text) and not PROC_CMDLINE.search(text), f"{rel(path)} reads argv or environ"


@pytest.mark.parametrize("path", all_shell(), ids=rel)
def test_syntax(path: Path) -> None:
    bash = shutil.which("bash")
    assert bash
    done = subprocess.run([bash, "-n", str(path)], capture_output=True, timeout=30, check=False)
    assert done.returncode == 0, done.stderr.decode("utf-8", "replace")


@pytest.mark.parametrize("path", all_shell(), ids=rel)
def test_no_forbidden_target(path: Path) -> None:
    if not FORBIDDEN_TARGETS_FILE.exists():
        pytest.skip("no local list of forbidden targets")
    text = path.read_text(encoding="utf-8")
    names = [n.strip() for n in FORBIDDEN_TARGETS_FILE.read_text(encoding="utf-8").splitlines() if n.strip()]
    assert not [n for n in names if n in text], rel(path)


# The detector proves itself: a broken regex would call every script clean.
CAUGHT = (
    ("rm", "rm -rf /srv/app/logs"), ("mv", "mv /etc/a /tmp/a"), ("tee", "printf x | tee /etc/motd"),
    ("chmod", "chmod 777 /srv"), ("mkdir", "mkdir -p /srv/new"), ("systemctl_write", "systemctl restart nginx"),
    ("systemd_run", "systemd-run --unit=x bash /srv/d.sh"), ("pm2_write", "pm2 restart api"),
    ("docker_write", "docker stop db"), ("docker_prune", "docker system prune -af"), ("signal", "pkill -f worker"),
    ("firewall", "iptables -F"), ("ufw_write", "ufw allow 22"), ("crontab", "/usr/bin/crontab -l"),
    ("git_write", "git reset --hard"), ("sed_inplace", "sed -i 's/a/b/' /etc/x"), ("network", "curl -fsS https://x"),
    ("eval", 'eval "$CMD"'), ("nohup", "nohup node x &"), ("sudo", "sudo -n id"), ("tempfile", 'w="$(mktemp)"'),
    ("file_redirect", 'printf x > /etc/hosts'), ("file_redirect", "# a commented > write"),
    ("apt_write", "apt-get install -y jq"), ("keygen_write", 'ssh-keygen -q -t ed25519 -f "$K"'),
    ("openssl_write", "openssl x509 -in a.pem -out b.pem"),
)
QUIET = (
    "df -PB1 2>/dev/null | awk 'NR != 1 { print $1 }'", "command -v jq >/dev/null 2>&1", "systemctl is-active nginx",
    "systemctl show ssh --property=NRestarts --value", "pm2 jlist", "docker ps --all", "ufw status",
    "apt-get -s -o Debug::NoLocking=true upgrade", "ssh-keygen -lf /root/.ssh/authorized_keys",
    "openssl x509 -noout -enddate -in c.pem", "ss -ltnH", "systemctl is-active certbot.timer",
    "for f in /etc/crontab /etc/cron.d/*; do", "read -r a b < /proc/loadavg",
)


@pytest.mark.parametrize("name,sample", CAUGHT, ids=[s for _, s in CAUGHT])
def test_detector_catches(name: str, sample: str) -> None:
    assert name in find_destructive(sample)


@pytest.mark.parametrize("sample", QUIET, ids=list(QUIET))
def test_detector_stays_quiet(sample: str) -> None:
    assert not find_destructive(sample)


def test_argv_detector_catches() -> None:
    assert PS_ARGV.search("ps -eo pid,user,comm,args --no-headers")
    assert PROC_CMDLINE.search('tr "\\0" " " < /proc/1/cmdline')
    assert not PS_ARGV.search("ps -eo pid,user:32,pcpu,etimes,comm --no-headers")
```
