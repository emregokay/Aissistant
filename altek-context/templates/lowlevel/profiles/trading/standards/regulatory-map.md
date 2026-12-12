# Regulatory Map

Which trading rules the controls of {{PROJECT_NAME}} answer, and the obligations that are not code:
real-time alerts, record retention, change records and the annual self-assessment. Control semantics stay in
their owner docs — limits and the kill switch in [domain/pre-trade-risk.md](domain/pre-trade-risk.md), clock
tiers and timestamp points in [standards/numerics-and-time.md](standards/numerics-and-time.md). This map is
engineering input, not legal advice: the compliance function confirms which rows apply.

## 1. Applicability

| Regime | Applies to | Demands of this repository |
|---|---|---|
| MiFID II Art. 17 + RTS 6 (Reg. 2017/589) | EU investment firms trading algorithmically, at every latency class | pre-trade controls, kill functionality, alerts ≤ 5 s, testing and conformance, stress test, annual self-assessment; Annex II order records (Art. 28) only for the HFT technique |
| HFT message-rate criterion (Reg. 2017/565 Art. 19) | EU | on average ≥ 2 messages/s in one instrument or ≥ 4 messages/s across all instruments of one venue, own account, over the preceding 12 months |
| RTS 25 (Reg. 2017/574) | EU venues and their members | business-clock accuracy by tier ([standards/numerics-and-time.md](standards/numerics-and-time.md)) |
| RTS 9 (Reg. 2017/566) | EU venues | the venue computes unexecuted orders to transactions per member, instrument and session — track your own ratio intraday |
| ESMA Supervisory Briefing ESMA74-1505669079-10311 (2026-02-26) | EU supervisors applying the unamended RTS 6 | all five pre-trade control types per instrument, quotes included; no sole reliance on venue controls; retest after threshold, kill or alert changes; AI/ML components covered |
| SEC Rule 15c3-5 | US broker-dealers with market access, sponsored access included | credit and capital thresholds, price, size and duplicate checks, restricted instruments and traders, immediate post-trade reports, direct and exclusive control, annual review + CEO certification |
| SEC Rule 17a-4 | US broker-dealers | retention and storage of order and execution records (§4) |
| FINRA Regulatory Notice 15-09 | FINRA members running algorithmic strategies | supervision: testing, change management, kill with a minimal number of steps, independent QA |
| CFTC 17 CFR 38.251(e)–(g) | US designated contract markets | exchange-based pre-trade controls on every electronic order and prompt notice of disruptions — the firm's orders meet them at the venue |

HARD RULE: pre-trade controls, kill functionality, 5-second alerts and algorithm testing apply at every
`lowlevel.latency_class`; only Annex II order records (RTS 6 Art. 28) and the HFT clock tier of RTS 25
depend on the HFT message-rate criterion.

- The repository keeps `docs/compliance/regulatory-matrix.md`: the regimes that apply to the firm and to
  {{EXCHANGE}}, and the rows of §2 instantiated, each naming its config key or code and its evidence.
- The HFT criterion is re-run on the trailing 12-month message rate at every self-assessment; its result
  selects the clock tier and whether Annex II records are produced.
- Not mapped by the kit (not researched): US Consolidated Audit Trail reporting (its clock rule is a row of
  [standards/numerics-and-time.md](standards/numerics-and-time.md) §5), the MiFIR review Reg. 2024/791 and RTS 6
  amendments after the 2026 briefing (unverified) — compliance adds those rows.

## 2. Control → regulation matrix

| Control | Kit owner | RTS 6 (EU) | SEC 15c3-5 / 17a-4 | CFTC 38.251 | FINRA 15-09 |
|---|---|---|---|---|---|
| Price collar, per order and rolling window | [risk](domain/pre-trade-risk.md) | Art. 15(1)(a) | (c)(1)(ii) price | (f) | market impact checks |
| Max order value | [risk](domain/pre-trade-risk.md) | Art. 15(1)(b) | (c)(1)(ii) size | (f) | — |
| Max order volume | [risk](domain/pre-trade-risk.md) | Art. 15(1)(c) | (c)(1)(ii) | (f) | — |
| Max message rate | [risk](domain/pre-trade-risk.md) | Art. 15(1)(d) | (c)(1)(ii) "over a short period" | (f) | outbound message thresholds |
| Repeated-execution throttle | [risk](domain/pre-trade-risk.md) | Art. 15(3) | — | — | order looping |
| Credit, capital, exposure | [risk](domain/pre-trade-risk.md) | Art. 15(4), 17(2) | (c)(1)(i) aggregate per customer | — | — |
| Duplicate order | [risk](domain/pre-trade-risk.md) | — | (c)(1)(ii) duplicative | — | — |
| Restricted instrument, unauthorised trader | [risk](domain/pre-trade-risk.md) | Art. 15(5) | (c)(2)(ii)–(iii) | — | access controls |
| Kill functionality | [risk](domain/pre-trade-risk.md) | Art. 12 | implied by (c)(1) | — | minimal number of steps |
| Real-time alerts ≤ 5 s | §3 | Art. 16(5) | immediate post-trade reports | (g) notify | real-time alerts |
| Real-time reconciliation | [operations](operations/trading-operations.md) | Art. 17(3), 13(9) | — | — | reconciliation processes |
| Conformance test per venue | [simulation](standards/simulation-and-replay.md) | Art. 6 | — | — | segregated testing |
| Stress test at 2 × the 6-month peak | [simulation](standards/simulation-and-replay.md) | Art. 10 | — | — | — |
| Change record | §5 | Art. 5(7), 11 | — | — | change management |
| Order records | §4 | Art. 28 | 17a-4(a), (b) | — | — |
| Business-clock accuracy | [numerics](standards/numerics-and-time.md) | RTS 25 Table 2 | — | — | — |

- Every order carries the algorithm and trader, desk or client ids that RTS 6 Art. 12 needs for a scoped
  kill and for attribution; the field set is owned by [domain/order-lifecycle.md](domain/order-lifecycle.md).

## 3. Real-time alerts

HARD RULE: an alert reaches the monitoring function ≤ 5 s after its triggering event (RTS 6 Art. 16(5))
through a channel that still works when the trading process is dead — never only from inside the engine.

| Trigger | Raised from |
|---|---|
| risk limit hit; reject burst above the threshold in the risk config | `RISK_*` decisions ([domain/pre-trade-risk.md](domain/pre-trade-risk.md)) |
| kill switch activated, manually or automatically | the kill path |
| venue session lost; venue halt or circuit breaker | gateway session state, market-data status |
| reconciliation break | [operations/trading-operations.md](operations/trading-operations.md) |
| clock offset beyond its tier | the sync-offset metric ([standards/time-and-clocks.md](standards/time-and-clocks.md)) |
| engine heartbeat missed | the monitor outside the engine |

- Alert latency = delivery time − event time, both UTC, measured in every drill; the drill maximum is ≤ 5 s.
- Execution reports reach surveillance ≤ 1 s after the fill — the kit's reading of 15c3-5 "immediate".
- Every alert rule names its runbook ([development/documentation.md](development/documentation.md) §5).
- Monitoring is staffed by a function not hierarchically dependent on the traders; its contact procedure
  is exercised in every drill.

## 4. Records and retention

The order record is the journal and its daily export — every order request, risk decision, venue message,
fill, cancel, limit change, override and kill
([architecture/trading-architecture.md](architecture/trading-architecture.md)). Logs are diagnostics, never
the record ([standards/low-latency-logging.md](standards/low-latency-logging.md)).

| Record | Retention | Basis |
|---|---|---|
| Orders and executions | the longest that applies: EU 5 years in Annex II fields (HFT technique); US 6 years, the first 2 easily accessible | RTS 6 Art. 28; 17a-4(a) |
| Order memoranda, communications | 3 years | 17a-4(b) |
| Change records, test and conformance evidence, self-assessments, clock-sync evidence | as orders (kit rule) | RTS 6 Art. 5(7), 9; RTS 25 |
| SBOM and provenance of every deployed build | as orders | [security/supply-chain-and-sbom.md](security/supply-chain-and-sbom.md) |

HARD RULE: order records are kept for the longest applicable period on WORM storage or with a complete
time-stamped audit trail (17a-4 as amended in 2022); the expiry job deletes only records past that period.

- Surveillance replays order and transaction data at ≤ 1 µs granularity and raises its alerts by the start
  of the next trading day (RTS 6 Art. 13(7)).
- The clock-sync service archives its accuracy evidence daily; a missing day is an alert, not a gap to
  backfill.

## 5. Change control

Material change (kit definition, extended in the matrix): strategy logic, parameters or model weights, ML
retraining included; risk limits, thresholds and the kill-switch path; alert triggers; OMS transitions; a
venue gateway, codec, session or order-entry setting; deploying an algorithm to a new venue or instrument.

| Field | Content |
|---|---|
| `change_id` | PR number + deployment id |
| `what` | components, config keys, limits, strategy and model versions |
| `made_by` · `approved_by` | author · designated approver; the stop-and-ask items of [development/ai-rules.md](development/ai-rules.md) §8 need the risk owner |
| `when` | merge and production-deployment times, UTC |
| `evidence` | CI run ids (`replay`, `latency`), parity report, conformance record for venue-facing changes ([standards/simulation-and-replay.md](standards/simulation-and-replay.md)) |
| `deployment_limits` | first-deployment caps: instruments, order value and count, position, venues (RTS 6 Art. 8) |
| `rollback_to` | the build id a rollback restores |

HARD RULE: no material change reaches production without a change record carrying every field above; the
deployment procedure of [operations/trading-operations.md](operations/trading-operations.md) refuses an
incomplete record.

- Testing runs in an environment separated from production; a new algorithm starts as a pilot inside its
  `deployment_limits`, with an independent QA sign-off (FINRA 15-09).
- A change to a threshold, the kill-switch logic or an alert trigger is retested before release; the
  self-assessment reviews the year's accumulated small recalibrations (ESMA briefing).

## 6. Annual self-assessment

HARD RULE: `docs/compliance/self-assessment-<yyyy>.md` is dated ≤ 12 months before a release; an older one
blocks the release, as the drill rule of [development/documentation.md](development/documentation.md) §5 does.

Owned by risk, reviewed by internal audit, article by article for RTS 6 (Art. 9); US firms add the 15c3-5
annual review and CEO certification. Every box links its evidence:

- [ ] All five RTS 6 Art. 15 control types are set per instrument, quotes included; a control judged not
      pertinent carries a written justification.
- [ ] Venue-side controls are documented after due diligence and never replace the firm's own
      ([domain/pre-trade-risk.md](domain/pre-trade-risk.md)).
- [ ] Kill-switch and business-continuity drills met the risk doc's targets within the last 12 months.
- [ ] Alert drills: maximum ≤ 5 s; post-trade reports ≤ 1 s.
- [ ] Stress test at 2 × the 6-month peak within 12 months; conformance records current for every venue.
- [ ] Change records complete for the period; retests done after threshold, kill or alert changes.
- [ ] HFT criterion re-run; clock tier and Annex II records match it; clock evidence archived with no gap.
- [ ] A record older than 2 years was restored from the archive and read back.
- [ ] Own order-to-trade ratio tracked intraday against each venue's limit (RTS 9).
- [ ] DEA and sponsored-access clients pass the firm's controls; their parameters are set by the firm only.
- [ ] Outsourced or vendor algorithms: testing documentation accessible; review and kill work without the
      vendor's consent.
- [ ] AI/ML components: retraining handled as a material change; EU AI Act (Reg. 2024/1689) considered.
- [ ] Monitoring staff independent of the traders; contact procedures tested.
- [ ] Material security breaches are reported to the competent authority with an incident report.

## Anti-patterns

- "RTS 6 does not apply, we are not HFT" in an ADR or the matrix — RTS 6 covers all algorithmic trading.
- Alerts raised only by the engine process — a dead engine alerts nobody.
- The application log used as the order record; a `find … -delete` cron on the record store.
- Threshold or parameter changes shipped as "config only" without a change record.
- A self-assessment copied from last year, boxes ticked without evidence links.
- A regime's articles restated in another doc — link this map.

## Sources

- 17 CFR 240.15c3-5, market access — https://www.law.cornell.edu/cfr/text/17/240.15c3-5
- SEC staff FAQ on Rule 15c3-5 — https://www.sec.gov/rules-regulations/staff-guidance/trading-markets-frequently-asked-questions/divisionsmarketregfaq-0
- 17 CFR 240.17a-4, records to be preserved — https://www.law.cornell.edu/cfr/text/17/240.17a-4
- FINRA Regulatory Notice 15-09 — https://www.finra.org/rules-guidance/notices/15-09
- FINRA Key Topic: Market Access — https://www.finra.org/rules-guidance/key-topics/market-access
- 17 CFR 38.251, CFTC electronic trading risk principles — https://www.law.cornell.edu/cfr/text/17/38.251
- RTS 6, Reg. (EU) 2017/589 — https://eur-lex.europa.eu/eli/reg_del/2017/589/oj/eng
- RTS 25, Reg. (EU) 2017/574 — https://ec.europa.eu/finance/securities/docs/isd/mifid/rts/160607-rts-25_en.pdf
- RTS 9, Reg. (EU) 2017/566 — https://ec.europa.eu/finance/securities/docs/isd/mifid/rts/160518-rts-9_en.pdf
- Reg. (EU) 2017/565, Art. 18–19 — https://eur-lex.europa.eu/eli/reg_del/2017/565/oj
- ESMA Supervisory Briefing on Algorithmic Trading (2026-02-26) — https://www.esma.europa.eu/sites/default/files/2026-02/ESMA74-1505669079-10311_Supervisory_Briefing_on_Algorithmic_Trading_in_the_EU.pdf

See also: [domain/pre-trade-risk.md](domain/pre-trade-risk.md) ·
[operations/trading-operations.md](operations/trading-operations.md) ·
[standards/simulation-and-replay.md](standards/simulation-and-replay.md) ·
[standards/numerics-and-time.md](standards/numerics-and-time.md) ·
[development/documentation.md](development/documentation.md)
