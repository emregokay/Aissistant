# Results and measurements

The two things the agent posts. A result answers one job. A measurement batch carries readings from the fixed rounds. In both, the agent reports what happened and the backend decides what it means: the ack's `state` and `outcome` are the backend's, and the agent stores nothing from them but the fact that it was acknowledged.

Status: **not yet run on a host.** Result bodies from a real probe run validate against the schema in a container; the measurement mapping below is a design, and no batch has been posted. Field shapes: `contracts/agent-result-request.schema.json`, `agent-measurement-batch.schema.json`.

## A result

<!-- IF:agent.systemd -->
| Field | From |
|---|---|
| `jobId` | The envelope's `id` |
| `exitCode` | The exit file's `EXIT_STATUS` when `EXIT_CODE=exited`; `null` otherwise. [architecture/exit-truth.md](architecture/exit-truth.md) |
| `exitSource` | `exit_file` when the file was read; `runner` when only the runner saw the ending; `agent` when the agent refused or lost the job |
| `timedOut` | `SERVICE_RESULT=timeout`, and nothing else |
| `refused` | The host refused to run it |
| `output` | The unit's output file, masked, then capped |
| `claimedVsActual` | A marker that contradicts the exit file, ≤ 300 characters, masked; omitted otherwise |
| `startedAt`, `finishedAt` | UTC with `Z`, from the host's clock. The schema's pattern refuses an offset |
<!-- /IF -->
<!-- IF:not agent.systemd -->
| Field | From |
|---|---|
| `jobId` | The envelope's `id` |
| `exitCode` | The status of `wait`, 0…255; `null` if the process was killed by a signal |
| `exitSource` | `runner`, because there is no exit file; `agent` when the agent refused or lost the job |
| `timedOut` | `timeout` exited 124 |
| `refused` | The host refused to run it |
| `output` | Captured to a file, masked, then capped |
| `startedAt`, `finishedAt` | UTC with `Z`, from the host's clock. The schema's pattern refuses an offset |
<!-- /IF -->

No exit code means `failed` on the backend, never success. One result per job: a second is `409`, which after a retry means the first one landed.

### Output

In this order: mask ([security/masking.md](security/masking.md)), then cap, then mark.

```bash
mask_output < "$output_file" | head -c "$MAX_OUTPUT_BYTES" > "$capped"
if [ "$(wc -c < "$capped")" -ge "$MAX_OUTPUT_BYTES" ]; then printf '\n[truncated]\n' >> "$capped"; fi
```

`MAX_OUTPUT_BYTES` is 60000, under the schema's 65536 with room for the marker. Masking after capping could cut a secret in half and let its first half through. The gateway masks and caps again; that is a second layer, not a reason to skip this one.

## A measurement batch

The agent never posts the probe's keys as they are. `agent/metrics.tsv` says which keys leave and what they are called:

```
# key                 layer       metric               unit
disk.max_used_pct     l2_system   sys.disk_used_pct    %
memory.used_pct       l2_system   sys.memory_used_pct  %
load.per_cpu          l2_system   sys.load_per_cpu     x
uptime.seconds        l2_system   sys.uptime_seconds   s
```

A key with no row stays in the output and is not a metric. The metric names are shared with the backend's threshold rules, so a new metric is a change on both sides, and a test checks that each mapped key is one a probe prints.

| Field | From |
|---|---|
| `batchId` | `/proc/sys/kernel/random/uuid`, kept with the batch: a retry reuses it |
| `jobId` | `null` for a timer's round; the job's id when a job produced it |
| `measuredAt` | `collected_at_epoch` of the output, never the moment of sending |
| `items[]` | One per mapped key, ≤ 200 per batch; split a larger set |

### One item

| Output says | `value` | `outcome` | `reason` |
|---|---|---|---|
| A number | The number | `ok` | — |
| `NA`, `unknown` or anything not a number | `null` | `bad_output` | The section's `.reason` |
| A section's `.reason` naming a timeout | `null` | `timeout` | The word |
| `permission_denied`, `denied` | `null` | `forbidden` | The word |
| A key absent while its section reads `not_installed`, `not_asked` | No item | — | — |
| Output with no `result=end` | `null` for every mapped key | `bad_output` | `truncated` |

The check for a number is exact: `^-?[0-9]+(\.[0-9]+)?$`. Pass it with `--argjson`, so it arrives as a number, and never as text.

A failed reading goes out as a `null` and is stored as one. Leaving it out would look like a reading that was skipped, and the reader's staleness rule would take longer to notice.

### What the gateway refuses

| Refused | Why, and what to do |
|---|---|
| A `metric` starting `ext.` or `tls.` | Those names belong to the outside view: a host cannot report on how it looks from outside. A certificate-file probe reports as `cert.*` |
| `layer` other than the four in the schema | `l0`, `l1` and `l6` are measured elsewhere |
| A `measuredAt` older than 24 h or 5 min ahead | Drop a batch past 24 h from the spool and log the count. Print the clock skew |
| A repeated `batchId` | `409` means it landed: remove it from the spool |

## The spool

A batch that cannot be posted waits in `/var/lib/{{AGENT_NAME}}/spool/`. It is bounded by count and by age: at 500 files or 24 h the oldest goes first, and a counter records how many were dropped. A disk filled by its own monitoring agent is the failure this rule exists for.

## Anti-patterns

- `0` for a failed reading, or a batch that skips failed items.
- `measuredAt` set to now.
- `value` sent as a string.
- A metric named after the raw output key.
- Output posted before masking, or masked after capping.
- A result that repeats the backend's `state` words.

See also: [protocol/poll-loop.md](protocol/poll-loop.md) · [standards/output-contract.md](standards/output-contract.md) · [security/masking.md](security/masking.md)
