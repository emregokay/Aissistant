# Edge Linux

The embedded-Linux image of {{PROJECT_NAME}}: distribution build, partitions, A/B updates, the systemd
service contract, real-time work, containers and on-device observability. NOT here: process memory locking
([standards/memory-and-ownership.md](standards/memory-and-ownership.md)), compiler hardening
([build/warnings-and-hardening.md](build/warnings-and-hardening.md)), device keys and TLS
([security/device-identity-and-crypto.md](security/device-identity-and-crypto.md)).

## 1. Distribution build

| Line | Support | Use |
|---|---|---|
| Yocto 6.0 wrynose (LTS) | to 2030-04 | default for new products; vendor BSPs delivered as layers; ≥ 2 products sharing layers |
| Yocto 5.0 scarthgap (LTS) | to 2028-04 | products already on it, with a dated move to 6.0 |
| Buildroot 2025.02.x (LTS) | still patched (2025.02.18, 2026-09-10); end date unverified | one product, one image, no package feed; 2026.08 (2026-09-04) only through an ADR — no successor LTS is announced |
| Yocto 5.1–5.3 (EOL), Yocto 6.1 (non-LTS, to 2027-04) | — | never shipped |

- Every layer — openembedded-core, meta-openembedded, the vendor BSP, meta-security, the updater layer — is
  pinned to a commit in a committed kas file or repo manifest; Buildroot pins its release tag and keeps the
  product defconfig, packages and overlays in a `BR2_EXTERNAL` tree. [PROJECT_MAP.md](PROJECT_MAP.md)
  records where they live.
- The kernel is a longterm line (6.12 or 6.18 as of 2026-09; real-time rules in §5). Application code builds
  with the image SDK (`bitbake <image> -c populate_sdk`, Buildroot `make sdk`) through a CMake toolchain
  file ([build/cmake.md](build/cmake.md)); dialect pins:
  [standards/language-editions.md](standards/language-editions.md).
- SBOM inputs come from Yocto `create-spdx` or Buildroot `make legal-info`; formats and publication:
  [security/supply-chain-and-sbom.md](security/supply-chain-and-sbom.md).

HARD RULE: a shipped image is built from an LTS line with every layer and recipe pinned —
`SRCREV = "${AUTOREV}"`, branch-only layer references and unpinned manifest entries never reach a release
build.

## 2. Image and partitions

| Partition | Content | Mount |
|---|---|---|
| Boot / env | bootloader, slot state, per-slot boot-attempt counter | not mounted by services |
| Rootfs A · rootfs B | image (erofs, squashfs or ext4) + dm-verity hash tree (≈ 8–10 % of the partition, or on a separate device) | `/`, read-only |
| Data | persistent state, logs, configuration overrides; encrypted (LUKS or fscrypt) with a TPM- or TEE-held key | `/data`, `nodev,nosuid,noexec` |

- Yocto: `IMAGE_FEATURES += "read-only-rootfs"`, `IMAGE_CLASSES += "dm-verity-img"` (meta-security),
  `DM_VERITY_IMAGE` = the product image, `DM_VERITY_IMAGE_TYPE` = `erofs`, `squashfs` or `ext4`,
  `INITRAMFS_IMAGE = "dm-verity-image-initramfs"` with `INITRAMFS_IMAGE_BUNDLE = "1"`. Buildroot: a
  post-image script runs `veritysetup format`.
- `/tmp` and `/run` are tmpfs; a service writes only its `ReadWritePaths=` directory `/data/<service>`.
- Production images ship no package manager (`package-management` absent; no `opkg`, `apt`, `dnf`) and no
  password login: `debug-tweaks`, `allow-empty-password`, `allow-root-login` and `empty-root-password` are
  absent from `IMAGE_FEATURES`; Buildroot leaves `BR2_TARGET_ENABLE_ROOT_LOGIN` unset.
- IMA appraisal is required only where executables can be installed on writable storage; with dm-verity
  and a `noexec` data partition it is optional.
<!-- IF:lowlevel.secure_boot -->
- The dm-verity root hash travels inside the signed initramfs or FIT image, never on an unsigned kernel
  command line; the verifying chain:
  [security/secure-boot-and-root-of-trust.md](security/secure-boot-and-root-of-trust.md).
<!-- /IF -->

HARD RULE: a production root filesystem is read-only and dm-verity-protected; writable state exists only on
the data partition, mounted `nodev,nosuid,noexec`.

## 3. A/B updates

| Updater | Minimum | Size (FOSDEM 2025) | Signature control | Pick when |
|---|---|---|---|---|
| RAUC | 1.15.2 (2026-03-27) | ~512 KB | bundles always signed; format `verity` or `crypt` — `plain` is forbidden (CVE-2026-34155) | default: image-based A/B, fleet backend chosen separately |
| SWUpdate | 2026.05.1 (2026-06-22) | ~1.3 MB | `CONFIG_SIGNED_IMAGES=y`, signed `sw-description` | one `.swu` must also carry co-processor or FPGA images through handlers |
| Mender | 5.1.0 (2026-05-12) | ~6.9 MB | `ArtifactVerifyKey` set in `mender.conf` | the Mender server (hosted or self-hosted) is the fleet backend |

- The updater and its version are recorded in an ADR and in [PROJECT_MAP.md](PROJECT_MAP.md).
- The bootloader boots a new slot at most 3 times, then falls back; the slot is committed (RAUC
  `rauc status mark-good`) only after every product unit sent `READY=1` and the self-test passed.
- The update keyring or CA sits in the verity-protected rootfs, never on `/data`.
- A release that changes an on-disk format keeps `/data` readable by the previous release until the new
  slot is committed; CI installs every release, fails its health gate on purpose and verifies the revert.
<!-- IF:lowlevel.connectivity -->
- Rollout cohorts, abort thresholds and campaign state:
  [standards/device-management-and-fleet.md](standards/device-management-and-fleet.md).
<!-- /IF -->

HARD RULE: the image carries exactly one A/B updater at or above the table minimum; it installs only signed
bundles, commits a slot only after the health gate and returns to the previous slot after 3 failed boot
attempts.

## 4. Service contract (systemd)

```ini
# <pkg>-<service>.service, shipped from the image layer: the shape every product unit starts from
[Unit]
StartLimitIntervalSec=300
StartLimitBurst=5
[Service]
Type=notify
ExecStart=/usr/bin/<pkg>-<service>
WatchdogSec=30s
Restart=on-failure
RestartSec=2s
ReadWritePaths=/data/<service>
```

- Sandbox set, mandatory in every unit; an exception carries a comment naming its reason:
  `ProtectSystem=strict` `ProtectHome=yes` `PrivateTmp=yes` `PrivateDevices=yes` `NoNewPrivileges=yes`
  `CapabilityBoundingSet=` (empty) `RestrictAddressFamilies=AF_UNIX AF_INET AF_INET6`
  `SystemCallFilter=@system-service` `SystemCallArchitectures=native` `MemoryDenyWriteExecute=yes`
  `LockPersonality=yes` `RestrictNamespaces=yes` `RestrictRealtime=yes` `RestrictSUIDSGID=yes`
  `ProtectKernelTunables=yes` `ProtectKernelModules=yes` `ProtectKernelLogs=yes` `ProtectControlGroups=yes`
  `UMask=0077`.
- `DynamicUser=yes` for units without persistent state; a unit that needs a device node uses
  `DevicePolicy=closed` + `DeviceAllow=<node> rw` instead of `PrivateDevices=yes`.
- Notify protocol: `READY=1` only after configuration validation and adapter self-test; `RELOADING=1` …
  `READY=1` around a reload; `STOPPING=1` on shutdown; `STATUS=` on every state change; `WATCHDOG=1` every
  `WatchdogSec`/2 from the main loop, never from a timer thread; a supervisor that detects a stalled worker
  sends `WATCHDOG=trigger`. An `APP_ASSERT` failure aborts and this contract restarts the unit
  ([standards/error-handling.md](standards/error-handling.md)).
- PID 1 drives the hardware watchdog: `RuntimeWatchdogSec=30s` (kit default) in `system.conf`.

HARD RULE: every product unit follows this shape — `Type=notify`, `WatchdogSec=` ≤ 30 s,
`Restart=on-failure`, the sandbox set — and passes `systemd-analyze security --threshold=30 <unit>` in CI:
overall exposure ≤ 3.0 (the option takes the score × 10; verify on the pinned systemd — the score is
heuristic).

## 5. Real-time work

| Deadline (kit heuristic) | Runs on | Kernel |
|---|---|---|
| < 1 ms, or a safety function | an MCU or co-processor core (`remoteproc` + RPMsg), not Linux | — |
| 1–10 ms | one Linux thread, `SCHED_FIFO` | `CONFIG_PREEMPT_RT=y`, mainline since 6.12 (2024-11-17) for x86, arm64 and riscv; 32-bit Arm: confirm `ARCH_SUPPORTS_RT` in the pinned kernel |
| > 10 ms | Linux threads, `SCHED_OTHER` | the image's standard kernel |

- Acceptance: `cyclictest` with a histogram (`-h`) under the product's worst-case load for 24 h;
  p99.99 < deadline / 10 (template default); the plot is attached to the release.
- The control-loop thread sets `SCHED_FIFO` and its CPU affinity itself; its unit grants
  `LimitRTPRIO=<priority>`, `LimitMEMLOCK=infinity` and `RestrictRealtime=no`; every other thread stays
  `SCHED_OTHER`. Locking and prefaulting memory:
  [standards/memory-and-ownership.md](standards/memory-and-ownership.md).
- Its priority sits above the threaded IRQ handlers it does not depend on (kernel default `SCHED_FIFO` 50)
  and below those of its own devices.

HARD RULE: a thread with a 1–10 ms deadline runs `SCHED_FIFO` on a `CONFIG_PREEMPT_RT=y` kernel ≥ 6.12, never
inside a container, and ships only with a passing `cyclictest` acceptance run on the product hardware.

## 6. Containers

| Device | Rule |
|---|---|
| < 512 MB RAM | no container runtime; applications are native units |
| ≥ 512 MB RAM and the updater delivers images | Podman ≥ 6.1 (6.1.2, 2026-09-16), rootless, started from Quadlet units that follow §4; images pinned by digest, signed and delivered by the updater |
| balenaOS product | balenaEngine inside balenaOS only (last standalone release v20.10.44, 2024-05-21) |
| every device | Docker Engine is a development-host tool, never part of a product image; `--privileged` containers are forbidden |

## 7. Observability

| Signal | Contract |
|---|---|
| Logs | journald: C `sd_journal_send()`, C++ Quill 13 (2026-08-30) with its systemd sink; `MESSAGE_ID=` (128-bit per event type, catalogued in `docs/observability/message-ids.md`), `PRIORITY=` ERR 3 · WRN 4 · INF 6 · DBG 7; `_`-prefixed fields are never set; levels and byte budgets: [standards/logging-and-tracing.md](standards/logging-and-tracing.md) |
| Metrics | Prometheus text on a loopback port (prometheus-cpp 1.3.0, 2024-11-03) or OTLP push (opentelemetry-cpp 1.29.0, 2026-09-13); series `process_start_time_seconds`, `<svc>_events_total{type}`, `<svc>_queue_depth`, `<svc>_dropped_total`, `<svc>_latency_seconds` (≤ 12 explicit buckets); ≤ 100 label values per series |
| Health | the §4 notify protocol; a container also serves `/healthz` (alive) and `/readyz` (`READY=1` sent, dependencies reachable) on its metrics port |
| Probes | USDT (`sys/sdt.h`) at ready, reload, queue drop, state change and reconnect — one NOP when detached; read in the field with bpftrace |

## Anti-patterns

- `SRCREV = "${AUTOREV}"`; `styhead`, `walnascar` or `whinlatter` layers in a release — pin an LTS commit.
- `mount -o remount,rw /`; writes outside `/data/<service>` — declare `ReadWritePaths=`.
- `debug-tweaks`, `allow-root-login`, `package-management` in `IMAGE_FEATURES`; `opkg` in a product image.
- `bundle-formats=plain`, no `format=` in a RAUC manifest, RAUC < 1.15.2 — `verity` bundles on 1.15.2+.
- `dm-mod.create=` or a root hash on an unsigned kernel command line — carry it in the signed initramfs.
- A unit without `ProtectSystem=strict`, `NoNewPrivileges=yes` or `SystemCallFilter=` — the sandbox set.
- `Type=simple` product units; `Restart=always` on the control loop; `WATCHDOG=1` from a timer thread — §4.
- A 1 kHz loop on a kernel without `CONFIG_PREEMPT_RT`, or inside a container — §5.
- `printf(` or `std::cout` as a service's log path — journald with `MESSAGE_ID=` and `PRIORITY=`.

## Sources

- Yocto Project release process — https://docs.yoctoproject.org/ref-manual/release-process.html · Releases — https://wiki.yoctoproject.org/wiki/Releases · Buildroot news — https://buildroot.org/news.html · Yocto hardening: dm-verity — https://ejaaskel.dev/yocto-hardening-dm-verity/
- RAUC — https://rauc.readthedocs.io/en/latest/ · changes — https://rauc.readthedocs.io/en/stable/changes.html · SWUpdate releases — https://github.com/sbabic/swupdate/releases · Mender releases — https://github.com/mendersoftware/mender/releases
- FOSDEM 2025, open source dual A/B update solutions — https://archive.fosdem.org/2025/events/attachments/fosdem-2025-6299-exploring-open-source-dual-a-b-update-solutions-for-embedded-linux/slides/237879/leon-anav_pyytRpX.pdf · Rugix, OTA update engines compared — https://rugix.org/blog/2026-02-28-ota-update-engines-compared/
- systemd-analyze(1) — https://man7.org/linux/man-pages/man1/systemd-analyze.1.html · systemd.exec(5) — https://man7.org/linux/man-pages/man5/systemd.exec.5.html · systemd.service(5) — https://man7.org/linux/man-pages/man5/systemd.service.5.html
- sd_notify(3) — https://man7.org/linux/man-pages/man3/sd_notify.3.html · systemd.journal-fields(7) — https://man7.org/linux/man-pages/man7/systemd.journal-fields.7.html
- KernelNewbies, Linux 6.12 — https://kernelnewbies.org/Linux_6.12 · OSADL latency plots — https://www.osadl.org/Latency-plots.latency-plots.0.html
- Podman releases — https://github.com/containers/podman/releases · balenaEngine releases — https://github.com/balena-os/balena-engine/releases
- prometheus-cpp — https://github.com/jupp0r/prometheus-cpp · opentelemetry-cpp — https://github.com/open-telemetry/opentelemetry-cpp · Quill — https://github.com/odygrd/quill

See also: [architecture/architecture.md](architecture/architecture.md) ·
[architecture/execution-model.md](architecture/execution-model.md) ·
[standards/watchdog-and-fault-handling.md](standards/watchdog-and-fault-handling.md) ·
[security/security-standards.md](security/security-standards.md) ·
[security/vulnerability-response.md](security/vulnerability-response.md)
