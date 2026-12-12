# Security probes

Signs that a host is not what it should be, read without changing it. A probe reports, and a person decides. A host that is compromised is not cleaned in place: it is rebuilt, after the evidence is taken.

HARD RULE: a security probe collects names, sizes, times, permissions and hashes, never contents. An evidence package is shared and kept for a long time; with an env file or a command line inside, it becomes an archive of secrets.

## The honest limit

A rootkit changes what the host's own tools answer: it can hide a process from `ps` and a file from `ls`. So this output proves nothing clean. Its value is in comparing against a baseline held elsewhere and against signals that are hard to fake from inside, such as `boot_id`, which changes on every boot and once contradicted a hardware-watchdog theory about a host's repeated restarts.

## Signals

| Signal | Reads | Rules |
|---|---|---|
| `/etc/ld.so.preload` | Absent, empty, or its lines with each library's identity and hash | A rootkit injects into every process through it. Present but unreadable is `unavailable`, never clean |
| Deleted binaries | `readlink /proc/<pid>/exe` holding `(deleted)` | The classic sign of a dropper. Cap the list |
| Unexpected listeners | `ss -ltnH`, `ss -lunH`, against a port list passed as a parameter | A backdoor sat on port 23 under another process's name. The list is a parameter: a fixed one goes stale and alarms become noise |
| High CPU | `ps -eo pid,user:32,pcpu,etimes,comm`, each with its `/proc/<pid>/exe` | The name can lie, the exe target says it runs from `/tmp`. No argv |
| Root-owned application runtimes | The same `ps`, against a runtime list printed in the output | A daemon whose master runs as root is excluded on purpose. A compiled binary is outside the measurement, and the output says what was watched |
| Executables in temp directories | `find <dir> -xdev -type f -perm -u+x`, one directory at a time | One call over all of them lets a missing `/dev/shm` fail the scan and lose a real finding in `/tmp`. Report per directory |
| Scheduled tasks | Identity, sha256, count of suspicious lines (URL, `base64`, `/tmp/`, `/dev/shm/`) | Never the lines. `/var/spool/cron/crontabs` is mode `1730`: print whether it could be read, or an incomplete count reads clean |
| Backup job definitions | Schedule, user and the program's base name | `0 3 * * * root PGPASSWORD=... pg_dump ...` is the normal shape, so arguments and inline assignments are never printed. A word holding `=` is masked |
| Authorized keys | `ssh-keygen -lf`: fingerprints; `stat`: mode and owner | One key shared across hosts is how a breach spread: comparing fingerprints is the reader's job. An unreadable file makes the total `unknown` |
| Private keys | The name only, if no public twin exists | The probe opens no private key |
| Host services | `fail2ban-client status`, `ufw status`: reads only | Without permission, `unavailable`: an empty rule list would read "no rules" |
| Logins | One pass of `awk` over `auth.log` under `timeout`, or `journalctl -u ssh --since -24h` | Three passes over a log of hundreds of megabytes takes minutes. Sources collect in an `awk` array |
| Unit files | Identity and sha256 of `/etc/systemd/system/*.service`, `.timer`, `.socket`, `.path` | A false service lands here, and a `.timer` starts a service too. `*` rows in `list-units` shift a column: handle them |
| Packages | `dpkg-query -W`, `dpkg --verify` | A verify mismatch is a finding: exit 1 is not an error. An empty package list is `unavailable` |

An empty `ps`, `list-units` or `dpkg-query` result is `unavailable`, because no running host has none. An empty `ss` is `unavailable` too, unless this host is declared to listen on nothing.

## sshd configuration

Read the files and never run the binary. Copy `sshd`'s own semantics, or the report lies on the safe side:

| Rule | A naive read says |
|---|---|
| Inside one file, the FIRST value wins | A later `no` wins, while the host accepts passwords |
| Stop at the first `Match`: what follows is conditional | A value that holds for one user only |
| Across files, `sshd_config.d/*.conf` come first on Debian, because `Include` is at the top of the main file | The main file's value |

## The evidence package

A larger probe for when a breach is suspected, run once. It writes nothing, not even a temp file: everything goes to stdout.

| Rule | Why |
|---|---|
| Each list has a ceiling and a `<list>.truncated` key; the count keeps going | A list cut with no mark is the quietest lie such a package can tell |
| `fingerprint()` returns the hash, or `absent`, `permission_denied`, `no_sha256sum` | "Could not look" and "not there" differ |
| `--` before a path | A path read from `ld.so.preload` was written by an attacker, and a leading `-` would be an option |
| A partly unmeasured total is not printed | `authkey.key_count=unknown`, `authkey.measured_key_count=3`, `.status=partial`: a low total reads "no such key" |
| Established connections listed with their peer | A command-and-control address appears here |

## Anti-patterns

- `cat` of a cron file, a unit file, an env file or a key.
- `ps aux`, `nginx -T`, `crontab -l`.
- Any action on a finding: stopping a process, removing a file, adding a firewall rule.
- A clean-looking summary line such as `security.status=clean`.

See also: [security/threat-model.md](security/threat-model.md) · [security/masking.md](security/masking.md) · [standards/probe-traps.md](standards/probe-traps.md)
