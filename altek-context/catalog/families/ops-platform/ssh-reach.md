# Reaching hosts over SSH

> Template note (delete on generation): emitted when `modules.ops.ssh` is true: a local operator tool pushes to hosts over SSH, with no pull agent. Proven by one desktop tool on a live fleet; every number below was measured there. Such a tool has no template yet, and its context is written by hand.

Every host this tool touches is live, and everything unit tests can fake here was faked wrongly once. Each rule below came from the first real connection.

## One exit

Starting a process, local or remote, lives in ONE module, and a test reading the source with `ast` enforces it. Tunnels and file transfer start nothing of their own: they pass through that module, so every check covers them. While this rule lived only in a doc, a service opened its own `bash -s` heredoc and nobody noticed.

Drive the OpenSSH binary, not a language's SSH library: a private key never enters an unsigned process, and jump hosts, the agent, multiplexing and the whole of `ssh_config` come free.

## Every call carries

```
-F <own ssh_config>          -o IdentitiesOnly=yes
-o StrictHostKeyChecking=yes -o UserKnownHostsFile=<own known_hosts>
-o ControlMaster=auto        -o ControlPath=<path>          -o ControlPersist=300
-o ConnectTimeout=10         -o ServerAliveInterval=15      -o ServerAliveCountMax=3
-o BatchMode=yes
```

- `-i` alone is not isolation: without `-F <own config>` the key in `~/.ssh/config` still wins, and a wrong key shows only on the server.
- An option value with a space is double-quoted. ssh re-parses a `-o` value like a config line even as one argv item: under `Application Support`, `UserKnownHostsFile` split in two and host key checking silently meant nothing.
- The user's `~/.ssh/config` and `known_hosts` are read only. A helper that opened the config with `"w"` lost four hosts and an alias while its docstring said it never touched that file.

## Results

| Timeout | Used for | Measures |
|---|---|---|
| Absolute | A short query | The whole call; on expiry the process is killed |
| Idle | A stream such as `pm2 logs -f` | Silence since the last line: an absolute watchdog cuts a live stream every session |

A timeout is never success. Exit 0 with empty stdout is `bad_output` unless the caller says the command prints nothing.

## Forbidden targets

One check, at the point where argv is built, on every path: command, stream, script, raw tunnel, file batch. It reads the name, hostname, private address, jump host and command text, and also the script body and the batch text, which travel over stdin and never appear in argv. A refusal returns `forbidden` and logs CRITICAL, and no process starts. Nine attack vectors were tried; in nine, nothing was spawned.

## Host keys

Your own `known_hosts` starts empty, on purpose: `accept-new` stores whoever answers first, and the first connection is the cheapest moment to sit in the middle.

HARD RULE: never "fix" a host key error with `accept-new`. The path is scan, show the fingerprint to a person, take their approval, write.

- **Scan output is untrusted.** It comes off the network. Keep only lines about the host you asked for: an attacker can append `gitlab.com ssh-ed25519 <their key>`. Refuse wildcards, comma-separated hosts, path traversal and DSA. One malformed line drops only that line, since dropping the whole scan lets one bad line block all trust.
- **Keying.** An entry is keyed by `Hostname`, never by the alias, or it never matches. Off port 22 the host field is `[host]:port`. A fingerprint is base64 of the SHA-256 of the raw key, padding removed, the same as `ssh-keygen -lf`.
- **A conflict is never resolved automatically.** A rebuilt host and a host in the middle cannot be told apart remotely: refuse and write nothing, until a person forgets the old key on purpose.
- **Better than a scan:** import from the user's own `known_hosts` with hostnames named explicitly, never "all". Hashed lines cannot be imported, so log their count, or a skip reads as "imported everything".
- **Out of band:** compare the scan with the host's own `/etc/ssh/ssh_host_*.pub`, read over a connection the user's key already trusts.

## Do not trip the host's own defence

A connection that never authenticates is an attack to the host. `ssh-keyscan` and a bare TCP probe both are, and fail2ban in `mode = aggressive` counts them: with `maxretry = 4` and `findtime = 10m`, four monitoring rounds cost a one-hour ban. The symptom misleads: port 22 refuses while port 80 answers, so it reads "SSH down" on a healthy host. One tool banned itself three times in a night, the third time with a config it had installed.

- A live ControlMaster proves the path. Ask `ssh -O check`, which stays on the local socket and answers true, false or "could not ask": then open no new TCP connection. That is one connection per app run per host, not per round.
- In a round with no handshake, the handshake time is `unknown`, reported beside a separate `reachable` reading. Never reuse an old value or write 0.
- Cache a host key scan per host, failures included: retrying a banned address deepens the ban.
- Every frequency decision (a monitoring round, a tunnel reconnect, a pre-deploy check) is taken knowing the ban threshold.

## Commands and output

- Shell code never sits in a language string. It is a `.sh` file fed to `bash -s` over stdin.
- Parameters are quoted by the language's quoting function or passed as a list. A secret never goes on argv: `ps` shows it.
- A test scans every script for destructive patterns (`rm`, `systemctl stop`, `pm2 restart`, `apt install`, a redirect to a file, `sed -i`, `chmod`, `git push`) and goes red; an allow-list opens only with a named write surface.
- JSON is optional, since `jq` is not everywhere: check with `command -v`, fall back to `key=value` lines, and parse on your side. No hand-escaped JSON.

## ControlPath length

A macOS unix socket path works up to 103 bytes, and `%C` expands to 40 characters. OpenSSH also adds 17 bytes while it creates the master socket. Compute the longest name ssh USES, not the socket's final name: a guard that counted 94 bytes let ssh produce 111, and every command failed with `path too long`, exit 255. Keep the socket under `~/.<app>/` with mode 0700: `~/Library/Caches` is too long, `$TMPDIR` too, and `/tmp` is writable by everyone.

## Anti-patterns

- `subprocess` outside the one module.
- `StrictHostKeyChecking=accept-new`, `no`, or a scan written straight to `known_hosts`.
- An outbound check run per round with no cache.
- An empty result reported as "no data".
- A test fixture hand-written for `ssh` or `sftp` output ([integrations/outbound-client.md](integrations/outbound-client.md) §Fixtures).

See also: [domain/measured-state.md](domain/measured-state.md) · [domain/monitoring-and-outcomes.md](domain/monitoring-and-outcomes.md) · [operations/security-operations.md](operations/security-operations.md)
