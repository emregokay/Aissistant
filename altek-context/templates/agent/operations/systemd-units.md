# systemd units

Fixed rounds run from timers on the host. The unit is the second wall around a probe: the scanner keeps a write out of the source, and the unit makes one impossible at run time.

Status: these unit files passed `systemd-analyze verify` and ran on a timer in a container with systemd 257 (Debian 13), where `df`, `systemctl is-active`, `ss` and `/proc` reads all worked under this hardening and a write outside `ReadWritePaths` was refused. Installing them on a real host is not specified here: [MAINTENANCE_NOTES.md](MAINTENANCE_NOTES.md) §Out of scope.

## One round

`units/{{AGENT_NAME}}-fast.service`:

```ini
[Unit]
Description={{AGENT_NAME}}: fast probe round

[Service]
Type=oneshot
User={{AGENT_USER}}
Group={{AGENT_USER}}
ExecStart=/srv/{{AGENT_NAME}}/agent/round.sh probe/system-fast.sh
TimeoutStartSec=45
NoNewPrivileges=yes
ProtectSystem=strict
ProtectHome=read-only
PrivateTmp=yes
PrivateDevices=yes
ProtectKernelTunables=yes
ProtectKernelModules=yes
ProtectControlGroups=yes
RestrictSUIDSGID=yes
LockPersonality=yes
MemoryDenyWriteExecute=yes
CapabilityBoundingSet=
AmbientCapabilities=
ReadWritePaths=/var/lib/{{AGENT_NAME}}
StandardOutput=journal
StandardError=journal
```

`units/{{AGENT_NAME}}-fast.timer`:

```ini
[Unit]
Description={{AGENT_NAME}}: fast probe round every 60 s

[Timer]
OnBootSec=60s
OnUnitActiveSec=60s
AccuracySec=5s
RandomizedDelaySec=10s
Persistent=false
Unit={{AGENT_NAME}}-fast.service

[Install]
WantedBy=timers.target
```

| Setting | Why |
|---|---|
| `Type=oneshot` | The unit is active while the round runs: a new round does not start over a slow one |
| `TimeoutStartSec` | The round's ceiling, under the cadence: a stuck probe ends with `Result=timeout`. `RuntimeMaxSec` has no effect on `oneshot`: a 2 s limit let an 8 s job finish (measured) |
| `OnUnitActiveSec`, not a calendar | It counts from the last start, so a long round pushes the next one instead of stacking |
| `RandomizedDelaySec` | Hosts do not all report in the same second |
| `Persistent=false` | A missed reading is not made up after a boot: an old time would read as a new measurement |
| `ProtectSystem=strict`, `ReadWritePaths` | The filesystem is read-only except the state directory: a write that got past the scanner fails here |
| `ProtectHome=read-only` | A probe can read a daemon's socket under a home directory and cannot write there. Whether a process manager's own client works under it has not been measured: `unavailable` is the honest result if not |
| `CapabilityBoundingSet=` empty | Nothing to escalate to, also through a setuid binary |

## Cadences

A cadence follows real cost, and one script holds one cadence: [standards/script-standard.md](standards/script-standard.md) §One script per cadence.

| Round | Every | Holds |
|---|---|---|
| Fast | 60 s | `/proc`, `df`, one `systemctl` question per unit |
| Slow | 300 s | Package simulation, unit details, containers, journal counts, clock sync |
| Security | 15 min | Indicators, when this repository has them |
| Certificates | 6 h | Certificate files on disk |

The backend reads an old value as `unknown` (its `domain/monitoring-and-outcomes.md`), so the fast round's cadence is part of the contract. Change it on both sides.

`round.sh` runs the probe under the unit's own limits and posts the mapped measurements: it is part of the agent tree and needs `curl`. A round whose post fails puts the batch in the spool, and the next round goes on.

## The loop's service

```ini
[Service]
Type=simple
User={{AGENT_USER}}
EnvironmentFile=/etc/{{AGENT_NAME}}/agent.env
ExecStart=/srv/{{AGENT_NAME}}/agent/loop.sh
Restart=always
RestartSec=10s
NoNewPrivileges=yes
ProtectSystem=strict
ReadWritePaths=/var/lib/{{AGENT_NAME}}
```

It is enabled only after approval: [protocol/enrollment-client.md](protocol/enrollment-client.md) §After the ack.
<!-- IF:agent.runner=rootless -->
A job started from this unit goes to the user's own manager, which needs no privilege: this hardening holds (measured). The loop exports `XDG_RUNTIME_DIR` itself: [architecture/exit-truth.md](architecture/exit-truth.md) §Rootless.
<!-- /IF -->
<!-- IF:agent.runner=root-owned -->
A plain user may not start a unit on the system manager, so the loop calls the runner through one `sudo` line. `NoNewPrivileges=yes` blocks `sudo`: leave it off this unit, and keep it on the probes' units. Not yet run.
<!-- /IF -->

## The runtime directory

`units/{{AGENT_NAME}}.tmpfiles`, installed under `/etc/tmpfiles.d/`:

```
<!-- IF:agent.runner=root-owned -->
d /run/{{AGENT_NAME}}      0750 root {{AGENT_USER}} 1d
d /run/{{AGENT_NAME}}/exit 0750 root {{AGENT_USER}} 1d
<!-- /IF -->
<!-- IF:agent.runner=rootless -->
d /run/{{AGENT_NAME}}      0700 {{AGENT_USER}} {{AGENT_USER}} 1d
d /run/{{AGENT_NAME}}/exit 0700 {{AGENT_USER}} {{AGENT_USER}} 1d
<!-- /IF -->
```

`/run` is empty after a boot, and a hook with no directory writes nothing. The mode protects the output files, which the service manager opens as `0644`. The age is the cleanup: `systemd-tmpfiles-clean.timer` removes what is older than a day. The loop deletes nothing.
<!-- IF:agent.runner=rootless -->

A rootless runner also needs `loginctl enable-linger {{AGENT_USER}}`, once, or the user's manager is not running.
<!-- /IF -->

## Checking units

`systemd-analyze verify units/*.service units/*.timer` where the tool exists. Run the real thing in a container with systemd as its first process: [development/testing.md](development/testing.md) §systemd in a container. A timer's first run is the place the hardening meets the probe.

## Anti-patterns

- `Restart=always` on a round: a broken probe restarts at full speed instead of waiting for the next round.
- A cron line instead of a timer, or `sleep 60` in a loop to make a cadence.
- `User=root` on a probe's unit.
- `Persistent=true` on a measurement.
- `StandardOutput=append:` on a round, and then reading the journal for it.

See also: [architecture/exit-truth.md](architecture/exit-truth.md) · [operations/ci.md](operations/ci.md) · [architecture/repository-layout.md](architecture/repository-layout.md)
