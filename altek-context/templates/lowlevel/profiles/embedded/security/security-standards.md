# Security Standards and Regulation

Which cybersecurity regulations and standards apply to {{PROJECT_NAME}} per market and product segment, the
compliance artifacts every device ships with, and which doc implements each requirement. NOT here: the
claimed coding standard ([standards/safety-standards-map.md](standards/safety-standards-map.md)), SBOM content
([security/supply-chain-and-sbom.md](security/supply-chain-and-sbom.md)), vulnerability handling and
reporting clocks ([security/vulnerability-response.md](security/vulnerability-response.md)).

## 1. Regulation and scheme catalog (status verified 2026-09-28)

| Scheme | Type | Dates | Core obligations |
|---|---|---|---|
| EU Cyber Resilience Act (CRA), Regulation (EU) 2024/2847 | mandatory, CE marking | in force 2024-12-10; reporting obligations from 2026-09-11; all other obligations from 2027-12-11 | Annex I Part I (product properties) and Part II (vulnerability handling); SBOM covering at least top-level dependencies; support period ≥ 5 years |
| EU RED delegated act 2022/30 | mandatory, radio equipment | applies from 2025-08-01; repealed by DR 2026/339 with effect from 2027-12-11 | Art. 3(3)(d)(e)(f): network protection, personal data and privacy, fraud |
| UK PSTI product security regime | mandatory | in force 2024-04-29 | no universal default passwords; published vulnerability-reporting contact with response timescales; published minimum update period with an end date; statement of compliance |
| ETSI EN 303 645 V3.1.3 | standard, consumer baseline | 2024-09; assessment spec TS 103 701 V2.1.1 | provision groups 5.1–5.13 plus clause 6 (data protection); V3 adds 5.6-4A (debug interfaces disabled or authenticated) and 5.13-1A (input validation) |
| NIST IR 8259A · IR 8259 Rev. 1 · IR 8425 · SP 800-213 | US guidance | 2020 · final 2026-04 · 2022 · 2021 | 6 device capabilities: identification, configuration, data protection, logical access to interfaces, software update, cybersecurity state awareness; Rev. 1 adds product lifecycle, end of life and threat modelling; IR 8425 = consumer profile; SP 800-213 = federal acquisition |
| US Cyber Trust Mark | voluntary FCC label | FCC order 2024-03; UL Solutions withdrew as Lead Administrator 2025-12-19, successor (unverified) | IR 8425-based testing; QR-code registry lists support period, VDP link, SBOM link, configuration guidance; excludes wired, medical and industrial products |
| PSA Certified | certification of the MCU root of trust and platform | Level 1 questionnaire v3.1 | 10 security goals; L2 = SESIP 25-day lab evaluation against scalable software attacks; L3 = substantial attack potential incl. physical and side-channel; L4 iSE/SE profile in beta |
| IEC 62443-4-1 / 62443-4-2 | standard, industrial components | 2018 / 2019; the CRA-alignment amendment of 4-2 is a draft (oprAA:2026), not published | 4-1: secure development lifecycle, 8 practices, maturity levels 1–4; 4-2: component requirements per FR1–FR7 at SL 1–4 for EDR, HDR, NDR, SAR |

## 2. Baseline per segment and market

| Segment | Market | Design baseline | Evidence |
|---|---|---|---|
| Consumer IoT | EU | CRA Annex I requirements, designed to EN 303 645 V3.1.3; radio products placed 2025-08-01 to 2027-12-10 also meet RED DA 2022/30 | technical documentation (§3), TS 103 701 V2.1.1 assessment |
| Consumer IoT | UK | PSTI conditions = EN 303 645 5.1-1/5.1-2 (passwords), 5.2-1 (reporting), 5.3-13 (support period) | statement of compliance |
| Consumer IoT | US | NIST IR 8425; Cyber Trust Mark when the label is wanted | lab test report, registry entry |
| Industrial component | any; the EU adds the CRA | IEC 62443-4-1 at maturity level ≥ 2 + 62443-4-2 at a declared SL-C per FR1–FR7 that meets the customer's SL-T | certificate or assessment report |
| US federal supply | US | SP 800-213 + IR 8259A | capability statement per IR 8259A |
| Every MCU platform | any | PSA Certified ≥ L1; L2 when devices are internet-reachable at scale; L3 when physical attackers are in scope | certificate of the chip / root of trust |

HARD RULE: every SKU is mapped to one baseline per target market before its design review;
`docs/security/compliance-matrix.md` lists each requirement with its owner doc (§5) and an evidence link,
and a release is blocked while a row for one of its markets has no evidence.

## 3. EU CRA: timeline and conformity route

- Reporting obligations apply since 2026-09-11, also to units placed on the market before 2027-12-11
  (Art. 69(3)); runbook and clocks: [security/vulnerability-response.md](security/vulnerability-response.md).
- From 2027-12-11 a product placed on the EU market carries CE marking under the CRA; RED DA 2022/30 or
  EN 303 645 conformity alone no longer suffices.
- Classify every product against Annex III/IV before choosing its route (verify the class lists against
  the OJ text; the examples below are the confirmed ones):

| CRA class | Conformity route |
|---|---|
| default | internal control (self-assessment) |
| important, class I (Annex III) | self-assessment only when a harmonised standard, common specification or EU certification scheme is applied in full; otherwise a notified body |
| important, class II (Annex III) | notified body |
| critical (Annex IV): smart-meter gateways, smart cards and secure elements | European cybersecurity certification scheme |

- The technical documentation (`docs/security/technical-file/`) holds the cybersecurity risk assessment
  ([security/threat-model-and-parser-hardening.md](security/threat-model-and-parser-hardening.md)), the SBOM,
  the support period, the conformity route and the test reports, ready for a market-surveillance request.
- A product without a field-update pipeline records its update route (service reflash, replacement) in the
  compliance matrix — Annex I requires vulnerabilities to be addressable through security updates.

## 4. Compliance artifacts

| Artifact | Required by | Minimum content | File | Due |
|---|---|---|---|---|
| Compliance matrix | this kit | SKU × market → baseline → requirement → owner doc → evidence link | `docs/security/compliance-matrix.md` | design review; updated every release |
| Security support period | CRA Art. 13; EN 303 645 5.3-13; PSTI condition 3 | start and end date (YYYY-MM-DD) per SKU; ≥ 5 years unless a shorter expected use is documented | `docs/security/support-period.md`, published on the product page | before the first unit ships |
| Vulnerability disclosure policy (VDP) | EN 303 645 5.2-1; PSTI condition 2; CRA Annex I Part II | public contact point; timelines for acknowledgement and status updates | `docs/security/vdp.md`, published | before the first unit ships |
| Statement of compliance | UK PSTI | conformity with the three PSTI conditions; support-period end date | `docs/security/statement-of-compliance.md` | with every unit on the UK market |
| Technical documentation | EU CRA (CE) | §3 contents | `docs/security/technical-file/` | before placing on the EU market |
| Cyber Trust Mark registry data | FCC programme (voluntary) | support period, VDP link, SBOM link, configuration guidance | registry entry | before the label is used |
| PSA Certified evidence | PSA Certified | L1 questionnaire v3.1 answers, or SESIP security target and lab report | `docs/security/psa/` | before the level is claimed |
| IEC 62443 declaration | IEC 62443-4-1 / 4-2 | SL-C per FR1–FR7; evidence per 4-1 practice (SM, SR, SD, SI, SVV, DM, SUM, SG) | `docs/security/iec62443/` | industrial components |

HARD RULE: the security support period is published with an explicit end date before the first unit ships
and, on the EU market, is ≥ 5 years unless the documented expected use is shorter — "lifetime", "TBD" or a
duration without a date is a defect.

HARD RULE: the VDP is public before the first unit ships and names a contact point and response
timelines; intake and triage follow [security/vulnerability-response.md](security/vulnerability-response.md).

HARD RULE: no device ships with a universal or guessable default password — a password is unique per device
and not derivable from public data such as a serial number or MAC address (EN 303 645 5.1-1/5.1-2, PSTI).

## 5. Where each requirement is implemented

| EN 303 645 V3.1.3 group | Implemented in |
|---|---|
| 5.1 No universal default passwords | §4; device credentials: [security/device-identity-and-crypto.md](security/device-identity-and-crypto.md) |
| 5.2 Manage reports of vulnerabilities | §4; process: [security/vulnerability-response.md](security/vulnerability-response.md) |
| 5.3 Keep software updated | patch process and SLA: [security/vulnerability-response.md](security/vulnerability-response.md) |
<!-- IF:lowlevel.ota -->
| 5.3 Keep software updated — the update mechanism | [standards/bootloader-and-ota.md](standards/bootloader-and-ota.md) |
<!-- /IF -->
| 5.4 Securely store sensitive security parameters · 5.5 Communicate securely | [security/device-identity-and-crypto.md](security/device-identity-and-crypto.md) |
| 5.6 Minimise exposed attack surfaces | [security/threat-model-and-parser-hardening.md](security/threat-model-and-parser-hardening.md) |
<!-- IF:lowlevel.secure_boot -->
| 5.6-4A Debug interfaces · 5.7 Ensure software integrity | [security/secure-boot-and-root-of-trust.md](security/secure-boot-and-root-of-trust.md) |
<!-- /IF -->
| 5.8 Personal data · 5.11 Deletion of user data · 5.13 Input validation · clause 6 | [security/threat-model-and-parser-hardening.md](security/threat-model-and-parser-hardening.md) |
| 5.9 Resilience to outages | [standards/watchdog-and-fault-handling.md](standards/watchdog-and-fault-handling.md) · power-loss safety: [standards/storage-and-nvm.md](standards/storage-and-nvm.md) |
| 5.10 Examine system telemetry | [standards/logging-and-tracing.md](standards/logging-and-tracing.md) |
| 5.12 Easy installation and maintenance | user documentation, referenced from the compliance matrix |

- The SBOM the CRA requires: [security/supply-chain-and-sbom.md](security/supply-chain-and-sbom.md); the
  SDK support windows that bound the support period: [standards/platform-sdks.md](standards/platform-sdks.md).

## Anti-patterns

- `admin`, `1234` or `password` defaults, or passwords derived from serial number or MAC — per-device secrets.
- A support period written as "lifetime", "TBD" or "5 years" without an end date — a YYYY-MM-DD end date.
- A VDP that exists only as an address in a PDF manual or behind a customer login — a public page.
- RED DA 2022/30 or EN 303 645 conformity presented as CRA conformity for units placed from 2027-12-11.
- EN 303 645 V2.1.1 or provision counts ("68 provisions") cited in compliance evidence — V3.1.3 clause IDs.
- A PSA Certified level, SESIP result or Cyber Trust Mark claimed before the certificate or registration
  exists, or for another chip revision or firmware version.
- The IEC 62443-4-2 CRA amendment treated as published — it is a draft.
- A compliance-matrix row without an evidence link, or evidence that points at `main` instead of the release.

## Sources

- ETSI EN 303 645 V3.1.3 — https://www.etsi.org/deliver/etsi_en/303600_303699/303645/03.01.03_60/en_303645v030103p.pdf
- BSI: EN 303 645 V3.1.3 and TS 103 701 V2.1.1 — https://www.bsi.bund.de/EN/Themen/Unternehmen-und-Organisationen/IT-Sicherheitskennzeichen/Informationen-Kategorie-Smarte-Verbrauchergeraete/Standard_und_Testspec_node.html
- Regulation (EU) 2024/2847 (CRA), EUR-Lex — https://eur-lex.europa.eu/eli/reg/2024/2847/oj/eng
- European Commission: Cyber Resilience Act — https://digital-strategy.ec.europa.eu/en/policies/cyber-resilience-act
- BSI: Cyber Resilience Act overview — https://www.bsi.bund.de/EN/Themen/Unternehmen-und-Organisationen/Informationen-und-Empfehlungen/Cyber_Resilience_Act/cyber_resilience_act.html
- European Commission: Radio Equipment Directive — https://single-market-economy.ec.europa.eu/sectors/electrical-and-electronic-engineering-industries-eei/radio-equipment-directive-red_en
- UK Government: PSTI product security regime — https://www.gov.uk/government/publications/the-uk-product-security-and-telecommunications-infrastructure-product-security-regime
- NIST IR 8259A — https://nvlpubs.nist.gov/nistpubs/ir/2020/NIST.IR.8259a.pdf
- NIST IR 8259 Rev. 1 — https://csrc.nist.gov/pubs/ir/8259/r1/final
- NIST IR 8425 — https://csrc.nist.gov/pubs/ir/8425/final
- NIST SP 800-213 — https://csrc.nist.gov/pubs/sp/800/213/final
- FCC: U.S. Cyber Trust Mark — https://www.fcc.gov/CyberTrustMark
- FCC DA-26-75A1 (2026-01-26) — https://docs.fcc.gov/public/attachments/DA-26-75A1.pdf
- PSA Certified: certification resources — https://www.psacertified.org/development-resources/certification-resources/
- GlobalPlatform: PSA Certified with SESIP — https://globalplatform.org/psa-certified-now-available-with-globalplatforms-sesip-evaluation-methodology/
- ISA: ISA/IEC 62443 series — https://www.isa.org/standards-and-publications/isa-standards/isa-iec-62443-series-of-standards
- Cisco: ISA/IEC 62443-3-3 (FR1–FR7, security levels) — https://www.cisco.com/c/en/us/products/collateral/security/isaiec-62443-3-3-wp.html
- EN IEC 62443-4-2:2019/oprAA:2026 (draft) — https://standards.iteh.ai/catalog/standards/sist/bd832d92-28db-4562-915e-edfb3d1cead3/sist-en-iec-62443-4-2-2019-opraa-2026

See also: [security/vulnerability-response.md](security/vulnerability-response.md) ·
[security/supply-chain-and-sbom.md](security/supply-chain-and-sbom.md) ·
[security/device-identity-and-crypto.md](security/device-identity-and-crypto.md) ·
[security/threat-model-and-parser-hardening.md](security/threat-model-and-parser-hardening.md) ·
[standards/safety-standards-map.md](standards/safety-standards-map.md)
