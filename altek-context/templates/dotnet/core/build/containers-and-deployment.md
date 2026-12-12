# Containers and deployment

How a built host reaches a machine: the SDK container publish, the base-image and non-root contract, the
resource limits the GC has to know about, the reverse-proxy edge and the systemd unit used instead of a
container on a dedicated host. It is NOT the home of the CI publish job
([build/ci-pipeline.md](build/ci-pipeline.md)), of version stamping and reproducible builds
([build/release-and-versioning.md](build/release-and-versioning.md)), of image signing and scanning
([security/secrets-and-supply-chain.md](security/secrets-and-supply-chain.md)) or of the shutdown drain and
health endpoints ([standards/hosting-and-lifecycle.md](standards/hosting-and-lifecycle.md)).

## 1. Deployment target

| Host kind | Target | Why |
|---|---|---|
| Service (Kestrel API, gRPC server) | container image, orchestrated | rolling deploy, horizontal scale |
| Worker or engine, shared infrastructure | container image (base per host SDK, §2) | one pipeline for all hosts |
| Engine on a dedicated latency host | systemd unit (§5) | pinned cores, no cgroup CPU throttling |

- The target is recorded in `PROJECT_MAP.md`. One image or unit runs exactly one process: `supervisord`, a
  cron sidecar inside the image or a second `ExecStart` is forbidden.
- Rollout: services roll with `maxUnavailable: 0` gated on `/health`; an engine holding an exclusive venue
  session is stop → drain → start on a single replica gated on `/health/startup`. Rollback redeploys the
  previous image digest or `current` symlink through the same gate.

## 2. Image build (`PublishContainer`)

Images are produced by the SDK: `dotnet publish -c Release /t:PublishContainer`. A `Dockerfile` exists
only when a `RUN` step is unavoidable (a native library the `-extra` image lacks); it is then multi-stage,
copies the `publish` output and ends with `USER app`.

| Property (Host `.csproj` or `-p:`) | Value |
|---|---|
| `ContainerBaseImage` (`Sdk.Web` host: service; engine or worker serving gRPC or the management port) | `mcr.microsoft.com/dotnet/aspnet:10.0-noble-chiseled` |
| `ContainerBaseImage` (`Sdk.Worker` host with no listener) | `mcr.microsoft.com/dotnet/runtime:10.0-noble-chiseled` |
| `ContainerBaseImage` (self-contained, AOT) | `mcr.microsoft.com/dotnet/runtime-deps:10.0-noble-chiseled` |
| `ContainerFamily` | `noble-chiseled`; `noble-chiseled-extra` for ICU or tzdata; `alpine` needs an ADR |
| `ContainerImageTags` | `X.Y.Z;X.Y;sha-<7-char sha>` from `release.yml`; `latest` is never pushed |
| `ContainerImageFormat` · `ContainerRuntimeIdentifiers` | `OCI` · `linux-x64;linux-arm64` (multi-arch) |
| `ContainerUser` | `app` (uid `$APP_UID` = 1654, the default since .NET 8); `root` forbidden |
| `ContainerPort` | `8080` (inferred from `ASPNETCORE_HTTP_PORTS`) plus the management port |
| `InvariantGlobalization` | `true` on a plain chiseled image (no ICU); `false` requires `-extra` |
| `PublishRepositoryUrl` | `true` — fills the `org.opencontainers.image.*` labels |

- The base tag names the runtime line of `{{DOTNET_TFM}}` (`10.0`) and moves with the monthly patch task of
  [standards/platform-baseline.md](standards/platform-baseline.md); the release records the image digest.
- Chiseled images have no shell, package manager, ICU or tzdata: hosts compute in UTC (`TimeProvider`);
  a host that formats local times or non-invariant cultures uses the `-extra` family.
- `appsettings.Development.json` is excluded from publish (`CopyToPublishDirectory="Never"`); Native AOT
  hosts publish `runtime-deps` images with `PublishAot=true` (readiness: release-and-versioning doc).

HARD RULE: the final image runs as the non-root `app` user; `ContainerUser=root` and `USER root` in a final
stage are forbidden.

HARD RULE: `InvariantGlobalization=true` on every plain chiseled image; ICU is never installed at runtime.

## 3. Resource limits and runtime knobs

| Limit | Rule | Runtime effect |
|---|---|---|
| CPU | integer quota, request = limit (`4`, not `3.5` or `500m`) | `ProcessorCount` = ceil(quota) at start |
| Memory | limit on every container; request = limit for engines | heap hard limit 75 % of it (min 20 MB) |
| Heap share | `System.GC.HeapHardLimitPercent` explicit when > 1 process shares the cgroup | not inherited |
| Root filesystem | read-only plus a writable `/tmp` (diagnostic IPC sockets) | no other writes |
| Stop | SIGTERM → `ConsoleLifetime`; grace period ≥ `ShutdownTimeout` + 10 s | hosting doc §4 |

GC mode: service hosts keep the Web SDK default (Server GC, DATAS on). A `DOTNET_gc*` variable in a
manifest or unit overrides a declared knob per environment and is never the only source.
<!-- IF:dotnet.profile=engine -->
Engine GC mode, tiering and the declaration site of every knob:
[standards/gc-and-runtime-config.md](standards/gc-and-runtime-config.md).
<!-- /IF -->

| Env var (manifest or unit; NAMES only) | Value | Owner |
|---|---|---|
| `DOTNET_ENVIRONMENT` / `ASPNETCORE_ENVIRONMENT` | `Production`, `Staging` | configuration doc |
| `ASPNETCORE_HTTP_PORTS` · `Management__Port` | `8080` · management listener | hosting doc §5 |
| `DOTNET_gcServer`, `DOTNET_GCHeapHardLimitPercent` | hexadecimal (`0x4B` = 75) | this doc, gc doc |
| `DOTNET_USE_POLLING_FILE_WATCHER` | `1` when `reloadOnChange` is used in a container | configuration doc |
| `SECTION__KEY` | secrets and per-environment options | secrets doc |

Probes map `livenessProbe` → `/alive`, `readinessProbe` → `/health`, `startupProbe` → `/health/startup`
on the management port; endpoint semantics and probe defaults are owned by
[standards/hosting-and-lifecycle.md](standards/hosting-and-lifecycle.md) §5.

HARD RULE: every container declares an integer CPU limit and a memory limit; a host that shares its cgroup
with another process sets `System.GC.HeapHardLimitPercent` explicitly.

<!-- IF:dotnet.profile=service -->
## 4. Behind the reverse proxy

TLS terminates at the ingress (Nginx, YARP, cloud load balancer); Kestrel listens on plain HTTP `8080`
inside the network. Kestrel-side TLS is configured only when hosts talk across an untrusted network.

```csharp
builder.Services.Configure<ForwardedHeadersOptions>(o =>
{
    o.ForwardedHeaders = ForwardedHeaders.XForwardedFor | ForwardedHeaders.XForwardedProto;
    o.ForwardLimit = 1;                 // trusted hops: 1 ingress; 2 behind CDN + ingress
    // KnownIPNetworks (System.Net.IPNetwork) / KnownProxies: the ingress subnet — never empty or "all"
});
app.UseForwardedHeaders();              // first middleware (order: request-pipeline.md)
```

| Rule | Value |
|---|---|
| Trusted proxies | `KnownIPNetworks` / `KnownProxies` from options (defaults: loopback only); `KnownNetworks` is obsolete in .NET 10 (ASPDEPR005 — an error under `TreatWarningsAsErrors`) |
| `X-Forwarded-Host` | processed only when the host generates absolute URLs |
| `UseHttpsRedirection` / `UseHsts` | never in an API host: TLS ends at the ingress and HSTS comes from the security-header policy ([architecture/request-pipeline.md](architecture/request-pipeline.md) owns the order) |
| `ASPNETCORE_FORWARDEDHEADERS_ENABLED` | forbidden outside Development: it trusts every proxy |
| Management endpoints | matched on `Connection.LocalPort` (the Host header is spoofable) |

HARD RULE: behind a proxy `UseForwardedHeaders` runs first and the proxies are named; a configuration that
trusts every upstream is forbidden.
<!-- /IF -->

## 5. systemd unit (dedicated host)

Framework-dependent publish (`dotnet publish -c Release -r linux-x64 --self-contained false`) into
`/opt/<name>/<version>/`; `/opt/<name>/current` is a symlink switched per release and back on rollback.
The runtime comes from the Microsoft package feed on the base-image patch cadence. The host calls
`AddSystemd()` (`UseSystemd()` on `IHostBuilder`) so `Type=notify` receives READY and STOPPING.

```ini
[Service]
Type=notify
WorkingDirectory=/opt/<name>/current
ExecStart=/usr/bin/dotnet /opt/<name>/current/{{ROOT_NAMESPACE}}.Host.dll
User=<name>
Restart=always
RestartSec=10
KillSignal=SIGINT
# ≥ HostOptions.ShutdownTimeout + 10 s
TimeoutStopSec=30
Environment=DOTNET_ENVIRONMENT=Production
# env file root:root 0600, SECTION__KEY lines · /var/lib/<name>: journal, snapshots · /run/<name>: sockets
EnvironmentFile=/etc/<name>/env
StateDirectory=<name>
RuntimeDirectory=<name>
RuntimeDirectoryMode=0750
UMask=0007
NoNewPrivileges=yes
ProtectSystem=strict
ProtectHome=yes
PrivateTmp=yes
RestrictAddressFamilies=AF_UNIX AF_INET AF_INET6
SystemCallFilter=@system-service
CapabilityBoundingSet=
```

- `ProtectSystem=strict` makes the filesystem read-only; each writable path is a `StateDirectory`,
  `LogsDirectory` or `RuntimeDirectory` line, never a `chmod` in a deploy script.
- systemd has no trailing comments (`KEY=value # note` keeps `# note` in the value): comments get own lines.
- `MemoryDenyWriteExecute=yes` stays off until a JIT smoke test on the target passes (unverified W^X
  interaction); console logs reach journald through the systemd console formatter of `AddSystemd()`.
<!-- IF:dotnet.profile=engine -->
- `CPUAffinity=` reserves the engine's cores when thread pinning is enabled
  ([standards/concurrency-and-channels.md](standards/concurrency-and-channels.md)); kernel-level core
  isolation belongs to host provisioning, not to the application.
<!-- /IF -->

HARD RULE: the unit runs as a dedicated non-root user with the hardening block above; `User=root`, a
missing `NoNewPrivileges=yes` or a non-empty `CapabilityBoundingSet=` fails review.

## Anti-patterns

- `ContainerUser>root`, `USER root` as the last stage instruction; `ContainerFamily` absent on a full image.
- `:latest` in `ContainerBaseImage` or in a pushed tag; a base tag off the `{{DOTNET_TFM}}` runtime line.
- `apt-get install` for ICU or tzdata (use `-extra`); `InvariantGlobalization=false` on plain chiseled.
- `cpu: 500m` / `cpu: 3.5`; a manifest without `resources.limits.memory`.
- `DOTNET_GCHeapHardLimitPercent=75` — env values are hexadecimal; declare the knob in runtimeconfig.
- `ASPNETCORE_FORWARDEDHEADERS_ENABLED=true` in production; `KnownNetworks.` (obsolete); an empty
  `KnownIPNetworks` after `.Clear()`.
- `UseHttpsRedirection()` / `UseHsts()` in an API host — TLS ends at the ingress; HSTS is a header-policy value.
- `Environment=…Password=…` inline in a unit file — secrets come from a 0600 `EnvironmentFile=`.
- `Type=simple` with `KillSignal=SIGKILL`; `TimeoutStopSec` below `ShutdownTimeout`; `Restart=no`.
- `supervisord`, `cron` or a second `ExecStart` in one image or unit; `appsettings.Development.json` shipped.

## Sources

- .NET container images — https://learn.microsoft.com/en-us/dotnet/core/docker/container-images
- Containerize with `dotnet publish` — https://learn.microsoft.com/en-us/dotnet/core/containers/sdk-publish
- Container publish configuration —
  https://learn.microsoft.com/en-us/dotnet/core/containers/publish-configuration
- Host ASP.NET Core on Linux with Nginx and systemd —
  https://learn.microsoft.com/en-us/aspnet/core/host-and-deploy/linux-nginx
- systemd.exec(5), systemd.syntax(7) — https://man7.org/linux/man-pages/man5/systemd.exec.5.html ·
  https://man7.org/linux/man-pages/man7/systemd.syntax.7.html
- GC runtime configuration — https://learn.microsoft.com/en-us/dotnet/core/runtime-config/garbage-collector
- `Environment.ProcessorCount` —
  https://learn.microsoft.com/en-us/dotnet/api/system.environment.processorcount
- Kubernetes probes —
  https://kubernetes.io/docs/tasks/configure-pod-container/configure-liveness-readiness-startup-probes/
- Native AOT deployment — https://learn.microsoft.com/en-us/dotnet/core/deploying/native-aot/

See also: [standards/hosting-and-lifecycle.md](standards/hosting-and-lifecycle.md) ·
[build/ci-pipeline.md](build/ci-pipeline.md) ·
[build/release-and-versioning.md](build/release-and-versioning.md) ·
[security/secrets-and-supply-chain.md](security/secrets-and-supply-chain.md) ·
[standards/configuration-and-options.md](standards/configuration-and-options.md) ·
[standards/platform-baseline.md](standards/platform-baseline.md)
