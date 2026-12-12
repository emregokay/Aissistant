# Example: a probe skeleton

A complete probe: copy it, keep its head and helpers, rename, replace its sections. Every value here is owned by [standards/script-standard.md](standards/script-standard.md), [standards/output-contract.md](standards/output-contract.md) and [standards/parameters.md](standards/parameters.md).

It passes the scanner and the harness of [examples/probe-test-harness.md](examples/probe-test-harness.md), and ran on real tools in a container: Bash 5, GNU coreutils, `mawk`, as root and as an unprivileged user. Not yet on a host.

`scripts/probe/system-fast.sh`:

```bash
#!/usr/bin/env bash
# probe/system-fast.sh -- the cheap round: uptime, memory, disk, unit states. READ-ONLY.
#
# Measures and never decides: thresholds belong to the backend. Reads /proc and
# asks status commands; nothing here changes the host and nothing escalates
# privilege. A field this user may not read says so. A timeout is not success.
#
# Output: key=value lines between the completeness markers. Without the end
# marker the output is truncated, and truncated means unknown.
#
# Usage: system-fast.sh [units=a:b:c]

set -euo pipefail
set -f
export LC_ALL=C
export LANG=C

readonly SCHEMA_VERSION=1
readonly SCRIPT_ID="probe/system-fast.sh"
readonly CMD_TIMEOUT_SECONDS=6
readonly UNIT_TIMEOUT_SECONDS=4
readonly UNKNOWN="unknown"
readonly NA="NA"
readonly DEFAULT_UNITS="ssh"
readonly DF_EXCLUDES="-x tmpfs -x devtmpfs -x squashfs -x overlay -x efivarfs"

# Read-only roots a test may point at a sample tree.
PROC_DIR="${PROBE_PROC_DIR:-/proc}"

kv() {
  local key="$1"
  local val="${2-}"
  [ -n "$val" ] || val="$UNKNOWN"
  printf '%s=%s\n' "$key" "$val"
}

have() { command -v "$1" >/dev/null 2>&1; }

# Removes the field separator and line ends: a name must not forge a row.
san() {
  local v="${1-}"
  v="${v//|/ }"
  printf '%s' "$v" | tr -d '\r\n'
}

if have timeout; then HAVE_TIMEOUT=1; else HAVE_TIMEOUT=0; fi
readonly HAVE_TIMEOUT

# No timeout binary, no call: an unbounded call is worse than a missing number.
limited() {
  if [ "$HAVE_TIMEOUT" -eq 1 ]; then
    timeout "$@"
  else
    return 127
  fi
}

# used / (used + available), the definition of the Capacity column of df. A divisor of
# zero is NA, never 0: btrfs and zfs report no inodes and a zero reads as plenty of room.
usage_pct() {
  awk -v u="${1:-0}" -v a="${2:-0}" -v na="$NA" 'BEGIN {
    cap = (u + 0) + (a + 0)
    if (cap <= 0) { print na } else { printf "%.1f", (u * 100.0) / cap }
  }'
}

units="$DEFAULT_UNITS"
arg_error=""
for arg in "$@"; do
  case "$arg" in
    units=*) units="${arg#units=}" ;;
    *) arg_error="unknown_argument" ;;
  esac
done
# A leading dash reaches the tool as an option, and quoting does not stop that.
case "$units" in
  "" | -* | *:-* | *..* | *[!A-Za-z0-9._:@-]*) arg_error="${arg_error:-invalid_value}" ;;
esac

printf '%s\n' "result=begin"
kv schema "$SCHEMA_VERSION"
kv script "$SCRIPT_ID"
kv collected_at_epoch "$(date -u +%s 2>/dev/null || printf '')"
kv host.name "$(san "$(hostname 2>/dev/null || printf '')")"
kv probe.user "$(san "$(id -un 2>/dev/null || printf '')")"
if [ "$HAVE_TIMEOUT" -eq 1 ]; then kv host.timeout_wrapper available; else kv host.timeout_wrapper missing; fi

# A rejected argument measures nothing: half a measurement reads as a pass.
if [ -n "$arg_error" ]; then
  kv probe.state rejected
  kv probe.reason "$arg_error"
  printf '%s\n' "result=end"
  exit 0
fi
kv probe.state measured

if [ -r "$PROC_DIR/uptime" ]; then
  read -r uptime_raw _idle_raw < "$PROC_DIR/uptime" || true
  kv uptime.seconds "${uptime_raw%%.*}"
  kv uptime.status ok
else
  kv uptime.status unavailable
  kv uptime.reason proc_uptime_unreadable
fi

# MemAvailable, not used: page cache counts as used and every healthy host reads full.
mem_total_kb="$(awk '/^MemTotal:/ { print $2 }' "$PROC_DIR/meminfo" 2>/dev/null || printf '')"
mem_avail_kb="$(awk '/^MemAvailable:/ { print $2 }' "$PROC_DIR/meminfo" 2>/dev/null || printf '')"
if [ -n "$mem_total_kb" ] && [ -n "$mem_avail_kb" ]; then
  mem_used_kb=$((mem_total_kb - mem_avail_kb))
  kv memory.total_kb "$mem_total_kb"
  kv memory.available_kb "$mem_avail_kb"
  kv memory.used_pct "$(usage_pct "$mem_used_kb" "$mem_avail_kb")"
  kv memory.status ok
else
  kv memory.used_pct "$NA"
  kv memory.status unavailable
  kv memory.reason memavailable_missing
fi

# Bytes, never -h: 12G/40G holds no percent and a threshold can never fire on it.
disk_count=0
disk_max_tenths=-1
disk_max_text="$NA"
# shellcheck disable=SC2086  # DF_EXCLUDES is a constant list of flags
if df_raw="$(limited "$CMD_TIMEOUT_SECONDS" df -PB1 $DF_EXCLUDES 2>/dev/null)"; then
  while read -r fs total used avail _cap mount_point; do
    case "$fs" in Filesystem | "") continue ;; esac
    [ -n "${mount_point:-}" ] || continue
    pct="$(usage_pct "$used" "$avail")"
    kv disk "$(san "$mount_point")|$(san "$fs")|$total|$used|$avail|$pct"
    disk_count=$((disk_count + 1))
    [ "$pct" != "$NA" ] || continue
    # The comparison is on tenths: 89.6 cut to 89 silences a threshold of 90.
    tenths="${pct%.*}${pct#*.}"
    if [ "$tenths" -gt "$disk_max_tenths" ]; then
      disk_max_tenths="$tenths"
      disk_max_text="$pct"
    fi
  done <<EOF_DISK
$df_raw
EOF_DISK
  kv disk.count "$disk_count"
  kv disk.max_used_pct "$disk_max_text"
  if [ "$disk_max_tenths" -lt 0 ]; then
    kv disk.status unavailable
    kv disk.reason no_filesystem_measured
  else
    kv disk.status ok
  fi
else
  kv disk.max_used_pct "$NA"
  kv disk.status unavailable
  kv disk.reason timeout_or_error
fi

# is-active prints its answer with a failing exit code, so the fallback cannot be an
# appended printf: capture first, and only an empty capture becomes query-failed. It
# also says inactive for a unit that is not installed, so LoadState is asked too.
if ! have systemctl; then
  kv systemd.status unavailable
  kv systemd.reason systemctl_missing
else
  unit_count=0
  for unit in ${units//:/ }; do
    active="$(limited "$UNIT_TIMEOUT_SECONDS" systemctl is-active -- "$unit" 2>/dev/null || true)"
    [ -n "$active" ] || active="query-failed"
    load="$(limited "$UNIT_TIMEOUT_SECONDS" systemctl show "$unit" --property=LoadState --value 2>/dev/null || true)"
    [ -n "$load" ] || load="query-failed"
    kv service "$(san "$unit")|$(san "$active")|$(san "$load")"
    unit_count=$((unit_count + 1))
  done
  kv systemd.count "$unit_count"
  kv systemd.status ok
fi

kv probe.elapsed_seconds "$SECONDS"
printf '%s\n' "result=end"
exit 0
```

What it prints on a host with one disk:

```
result=begin
schema=1
script=probe/system-fast.sh
collected_at_epoch=1793778656
host.name=host-a
probe.user={{AGENT_USER}}
host.timeout_wrapper=available
probe.state=measured
uptime.seconds=864000
uptime.status=ok
memory.total_kb=4010356
memory.available_kb=1398836
memory.used_pct=65.1
memory.status=ok
disk=/|/dev/vda1|62671097856|11217428480|48236953600|18.9
disk.count=1
disk.max_used_pct=18.9
disk.status=ok
service=ssh|active|loaded
service=ghost|inactive|not-found
systemd.count=2
systemd.status=ok
probe.elapsed_seconds=0
result=end
```

`ghost` is the case `LoadState` exists for: `is-active` says `inactive` for a unit that was never installed.

Before adding a section, take its tool's row from [standards/probe-traps.md](standards/probe-traps.md), or add one.
