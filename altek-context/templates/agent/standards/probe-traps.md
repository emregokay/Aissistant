# Probe traps

Each row is a way a probe answered with something other than the truth on a live host. The shell's own traps are [standards/shell-traps.md](standards/shell-traps.md).

## Disk and inodes

| Trap | What it reported | Rule |
|---|---|---|
| `df -h` | `12G/40G`: no percent in it, so the disk threshold could mathematically never fire | `df -PB1 -x tmpfs -x devtmpfs -x squashfs -x overlay -x efivarfs`: bytes. Compute the rate in the script |
| Used divided by total | ext4 reserves 5 % for root, so a disk full for the application read 95 % and no alarm fired | `used / (used + available)`, the definition `df`'s own `Capacity` uses |
| The rate cut to an integer | 89.6 read 89 against a threshold of 90 | Compare in tenths, print the text |
| Inodes ignored | Free bytes, and a host that cannot create a file | `df -PiB1`, reported separately |
| btrfs and zfs inode columns | All zero, so the rate read 0 % and "plenty of room" | A divisor of zero prints `NA` |
| No filesystem measured | A maximum of 0 read as an empty disk | `disk.max_used_pct=NA`, `disk.status=unavailable`, `.reason=no_filesystem_measured` |

## Memory and load

| Trap | What it reported | Rule |
|---|---|---|
| `used` from `free` | Page cache counts as used, so every healthy host read full | `MemTotal - MemAvailable` from `/proc/meminfo` |
| `MemAvailable` missing | A fallback to raw `used` | `memory.status=unavailable`: the wrong yardstick is worse than none |
| `SwapFree` missing | `swap_used = total`, a false 100 % and a critical alert; or an empty total turned into `0.0` beside `swap.total_kb=unknown` | Both fields present or `NA`. Its own `swap.status`, because memory may read while swap does not |
| Raw load | 3.0 is calm on four cores and a disaster on one | `load / nproc`; an unknown core count prints `NA` |

## A per-user process manager

A process manager such as PM2 runs one daemon per user. Everything below came from asking it.

| Trap | What it reported | Rule |
|---|---|---|
| `pm2 list && echo yes` | That it is installed, not that anything runs | Count `status == "online"` from its JSON |
| Asking as the wrong user | Its own empty daemon: `[]`, a valid answer that reads "0 processes" on a host with a full fleet | `[]` prints `pm2.status=empty_daemon` and no count. The reader treats it as unknown. Print `probe.user` and the home it looked in |
| The socket missing | `pm2 jlist` starts the daemon: a read with a side effect | Check `-S "$PM2_HOME/pub.sock"` first, or report `daemon_not_running` and never call it |
| Printing `jlist` | Every process's whole environment, database password included, sent down the channel | Project numbers with `jq` or `python3` and never print the raw JSON. Where only a state is needed, read `pm2 list --no-color` |
| Neither `jq` nor `python3` | A hand-rolled count | `parser_unavailable`: a wrong count is worse than none |
| `restart_time` arriving as text | `add` concatenated strings, and a process name carrying a newline opened a new key | `(.pm2_env.restart_time \| tonumber? // 0)`; pass every free-text field through a cleaner in both branches: `gsub("[\\r\\n\|]"; " ")` |
| Missing `uid` read as root | Every process declared root, or a real one hidden | Count `owner_unknown` apart. Root-owned is measured from the kernel (`ps`), not from the manager's own claim, which is empty exactly where it matters |
| Filtering a crash loop by `online` | A process that restarted thousands of times was caught `launching` each round, the filter removed it, and the host read green | Print every process with its state, restart count and start time. The reader judges a young process with a high count. A high count alone is not a loop: it grows on healthy processes too |

`HOME` under a transient unit is not a login's: find the daemon through `PM2_HOME`, set on purpose.

## Units

| Trap | What it reported | Rule |
|---|---|---|
| `active="$(systemctl is-active x \|\| printf failed)"` | `inactive` exits non-zero (3, or 4 for a unit that does not exist), so both printed: `inactivefailed`, which matches no threshold | `... \|\| true`, then replace only an empty capture with `query-failed` |
| `is-active` alone | `inactive` for a unit that is not installed, so half a fleet read critical with nothing broken | Ask `systemctl show x --property=LoadState --value` too: `not-found` is not down |
| `is-enabled` for "installed?" | On the hosts it ran on, an empty stdout for a unit that does not exist: indistinguishable from a failed query. systemd 257 prints `not-found` | `LoadState` answers it directly on both |
| A fixed unit list in the script | Went stale without anyone noticing | Units are a parameter: the caller holds the inventory |
| A failed query counted as down | An alarm about nothing | `query-failed` is unknown |

## Journal

| Trap | What it reported | Rule |
|---|---|---|
| A user who cannot read the system journal | `journalctl` shows that user's own journal and exits 0: "0 errors" | Decide the scope first: uid 0, or member of `systemd-journal` or `adm`. Otherwise print no count: `journal.reason=user_scope_only` |
| Quoting a log line | A connection string or a token in the output | Count lines. The only free text collected is a unit name |
| No line ceiling | Hundreds of thousands of lines held in a shell variable on a live host | `--lines=20000`, and a count at the ceiling reads `capped` |
| A short-format parse | The format changes with the version | `--output=json --output-fields=_SYSTEMD_UNIT`, the field read by name |
| `--grep` on an old systemd | Failed, and a `0` would say "never happened" | Print `unknown` |
| A wide window | The same errors recounted every round, and the trend vanished | A window of one round's order: `--since "1 hour ago"` at 5 minutes |

## Processes

HARD RULE: no probe reads `/proc/<pid>/cmdline`, `/proc/<pid>/environ` or a `ps` format with `args`, `cmd` or `command`. `node dist/main.js --db-url=postgres://user:PASSWORD@host/db` is an ordinary command line; a probe collecting it copies a stranger's secret into logs and records, and a masker catches only the shapes it knows.

The name and the `/proc/<pid>/exe` target are enough, and more honest: a name can claim `redis-server`, the target says it runs from `/tmp`. An empty `ps` is `unavailable`: no host has zero processes.

## Ports

| Trap | What it reported | Rule |
|---|---|---|
| `ss -p` as a non-root user | Missing process names read as nothing | `ss -ltnH` in the cheap round; a missing process field prints `no-process-info` and the port stays |
| TCP only | A backdoor listening on UDP | Ask `-lunH` too |
| Splitting an address on the first `:` | IPv6 addresses fell apart | The last `:` separates the port; strip the brackets |
| A port without its scope | `127.0.0.1:3010` and `0.0.0.0:3010` looked alike | Print the address. Loopback, private and public are the reader's split |
| A timeout read as no listeners | Rules about exposed ports turned green | `listen.status=unavailable`, no count |

## Files and scans

| Trap | What it reported | Rule |
|---|---|---|
| An unreadable directory | `*` does not expand, the loop never ran, the counter stayed 0 and the status read `ok`: "no sites here" | Test `-d`, `-r` and `-x` first: `missing`, `denied`, `ok`, three different reports. Counters read `unknown` |
| `find \| awk` | `awk` prints a number after `find` timed out or hit a closed subdirectory | Print `${PIPESTATUS[0]}` beside it: `0` complete, `124` timeout, else incomplete. An incomplete scan prints no count |
| Newest file as "backup exists" | A zero-byte dump looks like a 4 GB one in a listing | Print age, bytes, file count and how many are zero bytes |
| A newest file dated in the future | "Very fresh" | `clock_skew`, age `NA` |
| A timestamp that could not be read treated as 0 | Every project read stale, and the real drift hid in the noise | `unknown`, and no comparison |

## Certificates

| Trap | What it reported | Rule |
|---|---|---|
| `printf "%d"` on days left | 6 hours past expiry truncates to 0: "not expired", in the very window the first renewal opens | Decide expiry from the raw epoch; print days for reading |
| Asking the renewal tool | It can write | Read the file with `openssl x509 -noout` |
| A handshake instead of the file | Tells what the server presents and misses a renewed cert not yet loaded | Two questions, two probes. The file is the host's; the handshake belongs to the outside view |
| A non-numeric `date` result | A comparison silently on the wrong side | `case "$end_epoch" in "" \| *[!0-9]*)` reads `cert_unparsed` |
| No certificate found | `0 days left` | `tls.min_days_left=unknown`, `no_certificates_found` |

## Packages

`apt-get` runs only with `-s -o Debug::NoLocking=true`: nothing is downloaded or locked. Reboot need comes from `/var/run/reboot-required`. `dpkg --verify` exits non-zero when it finds a mismatch: that is a finding, not an error. Its output carries the result; only an exit above 1 is a failed scan.

## Anti-patterns

- `free -m`, `df -h`, `top -b`, `pm2 list` read with `grep`.
- A count printed after a failed or capped read.
- `ps aux`.
- "Up" decided from "installed".

See also: [standards/output-contract.md](standards/output-contract.md) · [standards/script-standard.md](standards/script-standard.md) · [security/masking.md](security/masking.md)
