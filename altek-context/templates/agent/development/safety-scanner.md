# Safety scanner

The rule "probes are read-only" lives in a test, not in a sentence. A destructive pattern in `scripts/probe/` turns the suite red and the change does not merge. Code: [examples/safety-scanner.md](examples/safety-scanner.md).

HARD RULE: the scan covers comments. A commented-out command revives the day someone deletes a `#`, so the probes' comments avoid these words as well. A scanner that skips comments keeps a loaded command in the file.

## What it refuses in `scripts/probe/`

| Group | Patterns |
|---|---|
| Files | `rm`, `mv`, `cp`, `dd`, `unlink`, `shred`, `mkfs`, `truncate`, `tee`, `chmod`, `chown`, `chgrp`, `ln -s`, `mkdir`, `touch`, `rmdir`, `mount`, `umount`, `swapon`, `swapoff`, `sed -i`, `mktemp` |
| Redirects | Any `>` left after removing `>/dev/null`, `2>/dev/null` and `>&N` |
| Services | `systemctl` with a changing verb, `systemd-run`, `pm2` with a changing verb, `docker` with a changing verb, `docker * prune`, `kill`, `pkill`, `killall` |
| Packages | `apt`, `apt-get` and `aptitude` with a changing verb and no simulate flag; `dpkg -i`, `-r`, `-P`; `apt-key` |
| Network | `curl`, `wget`, `scp`, `rsync`, `sftp`, `ftp`, `nc`, `ncat`, `socat` |
| Firewall, keys, accounts | `iptables`, `ip6tables`, `nft`, `ufw` with a changing verb; `ssh-keygen` without `-l`, `certbot`, `openssl ... -out`; `useradd`, `usermod`, `passwd` and the like; `crontab` as a command |
| Repository | `git` with a changing verb |
| Execution | `eval`, `nohup`, a line ending in `&`, `sudo`, `reboot`, `shutdown`, `poweroff`, `halt` |

It also requires, of every probe: a `bash` shebang, `set -euo pipefail`, `LC_ALL`, `READ-ONLY` in the first 40 lines, both markers, and `timeout ` somewhere in the text.

## What it refuses everywhere

In `scripts/`, `agent/`, `runner/` and `tools/`: `ps` with `args`, `cmd` or `command`, and `/proc/*/cmdline` or `environ`. `bash -n` on every file. No name from the local forbidden-targets list.

The agent tree needs `curl`, `mktemp` and `mv`; the hook needs `mv` and `chmod`. They live in their own trees for that reason, and those trees get these narrower checks. A helper moved from there into `scripts/probe/` meets the full scan at once.

## Words and matching

Word-boundary matching, not command-position matching. It catches more, and the language of the scripts carries the cost: choose a variable name that is not `cp`. A real false positive is fixed by rewording; only a true read-only form that cannot be reworded joins the quiet list, in the same commit.

`crontab` shows the shape: the command is refused, while `/etc/crontab` and `/var/spool/cron/crontabs/*` as paths are allowed, because reading them is how a persistence mechanism gets found. `/usr/bin/crontab` is still caught.

`>` inside an `awk` program is a redirect to this scanner. Write the comparison the other way around: `t < $3`.

## The detector proves itself

A check earns trust only by catching what it is meant to catch. A broken regex would call every script clean, in the same green.

| Test | Holds |
|---|---|
| Caught samples | One real line per pattern: `rm -rf /srv/app/logs`, `systemctl restart nginx`, `printf x > /etc/hosts` |
| Quiet samples | Every read-only form the probes really use: `systemctl is-active nginx`, `pm2 jlist`, `apt-get -s -o Debug::NoLocking=true upgrade`, `openssl x509 -noout -enddate -in c.pem` |
| Not empty | The scan found at least one probe. A glob that matches nothing stays green forever |
| Tree shape | No subdirectory and no file other than `.sh` in `scripts/probe/` |
| One detector | Any other test that needs it imports it: two detectors, two truths |

Where a repository holds old scripts that do write, a fixed quarantine list names them, and a test asserts each really is caught. That makes the quarantine a measured result, and proves the detector on real code as well as on samples.

## Adding a kind

A new tree does not inherit these rules, and a tree the scanner does not know fails the suite. Name it and decide its scan before writing a file there. This rulebook has one read-only kind. A write tree is a separate design, with its own allow-list and its own gate: [MAINTENANCE_NOTES.md](MAINTENANCE_NOTES.md) §Out of scope.

## Anti-patterns

- A scanner that strips comments first, "to reduce noise".
- An inline exemption marker such as `# scanner: ignore`.
- A second detector in another test file.
- A pattern added with no caught sample.
- `pytest.skip` on a read-only test.

See also: [development/testing.md](development/testing.md) · [standards/script-standard.md](standards/script-standard.md) · [operations/ci.md](operations/ci.md)
