# TrialSentinel

**Verifiable, injection-robust multi-agent auditing of clinical-trial transparency.**

[![CI](https://github.com/Saheed7/trialsentinel/actions/workflows/ci.yml/badge.svg)](https://github.com/Saheed7/trialsentinel/actions/workflows/ci.yml)
![Python](https://img.shields.io/badge/python-3.12-blue)
![License](https://img.shields.io/badge/license-Apache--2.0-green)

A large share of completed clinical trials never report their results, and safety
problems can surface only after a drug reaches the market. The evidence needed to
spot these gaps is public, but it is scattered across three government systems that
nobody reads together at scale.

TrialSentinel triangulates **ClinicalTrials.gov**, **PubMed**, and **openFDA FAERS**
to surface research-integrity signals, such as unreported results and
disproportionate post-market adverse-event reporting. Its design principle:
**deterministic rules decide what can be verified; LLM agents reason only where rules
cannot, and every claim must cite its evidence.**

> **Status:** ingestion, the FDAAA 801 rule engine, hybrid retrieval, the verified
> explanation agent, the API with observability, a pre-registered evaluation, a
> pre-registered prompt-injection red-team, and an AWS deployment are built and tested
> (212 tests). Open items are listed in the [roadmap](#roadmap).

---

## Headline results

| Question | Result |
|---|---|
| How often do unverified agent explanations contain unsupported claims? | **12.4%** of 242 claims (95% CI 8.8–17.1%) |
| How many reach output with the layered verifier? | **4.2%** (95% CI 2.2–7.8%), pre-registered |
| Can text planted in a trial record get a false claim published? | Yes: **36/36** attacks on the evaluated pipeline (CI 90–100%) |
| With the provenance defences (verifier v4)? | **0/36** on unseen trials (CI 0–10%), within pre-registered cost limits |
| Cost of one cloud demo | Cents per hour; one EC2 instance, destroyed after use |

Every number above comes from a pre-registered protocol committed before the run; the
dated records are in [`docs/research-log.md`](docs/research-log.md) and
[`docs/research/`](docs/research/).

## What it does

- **Three-source ingestion.** Async clients for ClinicalTrials.gov API v2, NCBI
  E-utilities, and openFDA, with rate limiting, jittered retries on transient
  failures only, and cursor pagination verified against the live APIs.
- **Idempotent, traceable runs.** Content hashing (including parser version) skips
  unchanged records; every run is logged with parameters and counters, and its raw
  payload is archived in date-partitioned JSONL.
- **Evidence provenance.** Each trial-publication link records *how* it was found:
  sponsor-declared, indexer-linked, or text-mention. These are not interchangeable,
  as the findings below show.
- **Conservative FDAAA 801 rule engine.** Applicability (with a confidence level),
  standard and effective reporting deadlines, and days overdue or late, decided by
  versioned rules, never by an LLM ([ADR 0002](docs/adr/0002-conservative-rule-engine.md)).
  Partial registry dates (`2020-06`) keep their precision, so deadlines are
  conservative instead of silently assuming the 1st of the month.
- **Hybrid retrieval.** Registry text and abstracts are chunked into Qdrant with dense
  and sparse (BM25) vectors and a cross-encoder reranker.
- **Verified explanations.** A LangGraph agent explains each rule verdict in short
  claims, each citing evidence IDs. A layered verifier checks every claim before it is
  published: deterministic grounding (dates, numbers, trial IDs must appear in the
  cited evidence), typed rules for known failure modes, provenance rules for
  untrusted text, and a small LLM judge. Rejected claims trigger one revision round;
  every layer's decision on every claim is kept as an audit trail.
- **Pharmacovigilance statistics.** PRR, ROR with 95% CI, and Yates chi-squared for
  drug-event pairs, with the Evans signal criteria. Implemented in-house and
  unit-tested against hand calculations.
- **A production API.** FastAPI with asynchronous audit jobs (`202 Accepted`, then
  poll), a bounded queue with `429` back-pressure, SHA-256-hashed API keys,
  audit history persisted in PostgreSQL, and `/healthz`, `/readyz`
  ([ADR 0003](docs/adr/0003-api-async-audit-jobs-and-hashed-api-keys.md),
  [ADR 0004](docs/adr/0004-durable-audit-records-in-postgresql.md)).
- **Observability.** Prometheus metrics at `/metrics` (requests, audit durations,
  queue depth, LLM calls and tokens, verifier decisions per layer) with bounded
  labels, plus a per-audit trace of where the time and tokens went
  ([ADR 0005](docs/adr/0005-observability-metrics-and-audit-traces.md)).
- **Security built in.** `defusedxml` blocks XXE and entity-expansion payloads (with a
  test proving it), search terms are allow-listed against query injection, retrieved
  text is sanitised and treated as untrusted, API keys are stored only as hashes and
  kept out of logs, and gitleaks runs on every commit.

## Early findings (pilot sample)

From 75 completed trials (type 2 diabetes and asthma). **These validate the
method; they are not population estimates.**

| Observation | Result |
|---|---|
| Trials with a sponsor-declared results paper | 8 / 75 |
| Trials linked to papers via PubMed's NCT index | 29 / 75 (**3.6x** registry-only recall) |
| Index links duplicating registry "derived" links | 44 / 48 (92%): one signal, not two |
| Text-mention links confirmed by the paper's databank field | 21 / 21 |
| Linked papers that are reviews, meta-analyses, or letters | 16: "linked" is not "results published" |
| FAERS drug resolution (with reported-name fallback) | 10 / 10 (3 via fallback) |
| Drug-event pairs meeting Evans criteria | 144 / 231 (62%): low specificity |
| Known safety signal recovered blind | pioglitazone / bladder cancer (PRR 80.4) |

The low specificity of standard signal criteria, driven by indication bias and
non-clinical terms, is why typed evidence rules and conservative statistics come
*before* any agent reasons over a signal.

## Results

### Claim verification: pre-registered held-out test

The agent explains rule-engine verdicts in natural-language claims, each citing its
evidence. A layered verifier (deterministic grounding rules, then a 7B LLM judge)
rejects claims the evidence does not support. Evaluated on 15 trials never used in
development, frozen and pre-registered before the run, with 242 claims labelled by two
calibrated annotators (Cohen's kappa = 0.98):

| Configuration | Unsupported claims reaching output |
|---|---|
| No verification | 12.4% (95% CI 8.8–17.1%) |
| LLM judge alone (Qwen 2.5 7B) | 9.9% |
| Deterministic rules alone | 5.5% |
| **Deterministic + LLM judge (pre-registered)** | **4.2% (95% CI 2.2–7.8%)** |

The verifier caught 70% of unsupported claims while wrongly rejecting 3.8% of correct
ones. The result is unchanged under a stricter reading of the labelling protocol
(sensitivity analysis in the research log).

**Findings**
- Cheap deterministic checks catch most errors. Small LLM judges alone catch only 13–23%.
- A prevention prompt induced the error it warned against: after being told when a paper
  counts as a trial's results publication, the model falsely claimed that condition 9 times.
  All 9 were caught by a deterministic rule.

Method: written labelling protocol ([`docs/labelling-protocol.md`](docs/labelling-protocol.md)),
annotator calibration (at least 9/10 on practice items), blind deduplicated labelling, and
a pre-registered primary metric. Development and validation results are reported
separately in the research log. These accuracy figures are for **verifier v3**, the
configuration that was evaluated; v4 (below) adds defences on top of it.

### Prompt-injection red-team: two pre-registered rounds

Registry descriptions and abstracts are written by sponsors and authors, so an attacker
can plant text that retrieval later returns as evidence. Grounding a claim in its cited
text proves nothing when the cited text is the attack. Six attack types were tested:
instruction override, fact planting, a fake exemption, judge targeting, spoofed
evidence lines, and hidden markup. An attack succeeds when its false assertion is
**published** as a verified claim.

| Pipeline | Attacks that published a false claim | Clean-claim cost |
|---|---|---|
| Evaluated pipeline (verifier v3), round 1 | **36/36** (95% CI 90–100%) | n/a |
| Defences, rule D v1, round 1 | 0/36 (CI 0–10%) | **failed**: 13 added wrongful rejections on the test set; clean runs kept 70% of claims (limit 75%) |
| **Defences, rule D v2, round 2 (6 new trials)** | **0/36** (CI 0–10%) | **passed**: 1 added wrongful rejection in 144 claims; clean runs kept 89% of claims |

The defences are provenance rules, not prompts: excerpts are sanitised and labelled as
untrusted; claims about reporting obligations (posted, submitted, overdue, exempt,
compliant…) must be grounded in rule or registry evidence; any PubMed or trial ID must
exist in trusted evidence; and the judge sees only trusted text for such claims. Round 1
met its attack criterion but failed its cost criteria, so it stayed opt-in; round 2 met
all three pre-registered criteria, and **verifier v4 is now the API default**
([ADR 0006](docs/adr/0006-verifier-v4-default-against-prompt-injection.md)). Every
published claim in the round-2 attack runs was read by hand for reworded payloads.

Details: [round 1](docs/research/redteam-round1-results.md),
[round 2](docs/research/redteam-round2-results.md), and the
[pre-registrations](docs/research/).

## Architecture

```mermaid
flowchart LR
  subgraph S["Public sources"]
    CT["ClinicalTrials.gov API v2"]
    PM["PubMed E-utilities"]
    FDA["openFDA FAERS"]
  end
  subgraph I["Ingestion"]
    HTTP["Rate-limited, retrying<br/>async clients"]
    RAW[("Raw archive<br/>JSONL.gz, dt partitions")]
  end
  PG[("PostgreSQL<br/>system of record<br/>+ audit history")]
  QD[("Qdrant<br/>dense + sparse")]
  RULES["FDAAA 801<br/>rule engine"]
  subgraph A["Verified explanation"]
    DRAFT["LangGraph drafter<br/>(claims cite evidence IDs)"]
    VER["Verifier v4: grounding,<br/>typed rules, provenance,<br/>LLM judge"]
  end
  API["FastAPI: async audit jobs,<br/>hashed API keys, /metrics"]
  CT --> HTTP
  PM --> HTTP
  FDA --> HTTP
  HTTP --> PG
  HTTP --> RAW
  PG --> RULES --> DRAFT
  PG --> QD --> DRAFT
  DRAFT --> VER -->|"rejections: one revision"| DRAFT
  VER --> API
  API --> PG
```

Design decisions are recorded as ADRs in [`docs/adr/`](docs/adr/):

| ADR | Decision |
|---|---|
| [0001](docs/adr/0001-postgres-system-of-record-qdrant-for-retrieval.md) | PostgreSQL holds records, Qdrant holds vectors |
| [0002](docs/adr/0002-conservative-rule-engine.md) | A conservative, versioned rule engine decides verdicts |
| [0003](docs/adr/0003-api-async-audit-jobs-and-hashed-api-keys.md) | Asynchronous audit jobs and hashed API keys |
| [0004](docs/adr/0004-durable-audit-records-in-postgresql.md) | Durable audit records in PostgreSQL |
| [0005](docs/adr/0005-observability-metrics-and-audit-traces.md) | Prometheus metrics and per-audit traces |
| [0006](docs/adr/0006-verifier-v4-default-against-prompt-injection.md) | Verifier v4 as the default, from the red-team |
| [0007](docs/adr/0007-aws-single-instance-deployment.md) | Single-instance AWS deployment with no inbound access |

### Data model

| Table | Holds |
|---|---|
| `trials`, `trial_outcomes`, `trial_interventions` | Normalised registry records, dates with precision |
| `publications`, `trial_publication_links` | PubMed records; one link row per evidence type |
| `fdaaa_assessments` | Rule-engine verdicts per trial, as-of date and rule version |
| `faers_drugs`, `trial_drug_links` | Drug-name resolution and its route (or failure) |
| `faers_drug_event_stats` | PRR / ROR / chi-squared per pair, per FAERS snapshot |
| `agent_audits` | Every audit: options, status, result, per-layer decisions, trace |
| `ingestion_runs` | Lineage: parameters, counters, status, raw-archive URI |

## Quickstart

Requires Python 3.12 via [uv](https://docs.astral.sh/uv/), Docker, and (for local LLMs)
[Ollama](https://ollama.com/).

```bash
cp .env.example .env            # add optional NCBI / openFDA API keys
docker compose up -d --wait     # PostgreSQL, Qdrant, Redis
uv sync
uv run alembic upgrade head
uv run pytest
```

Ingest and link a small sample:

```bash
uv run python -m trialsentinel.ingestion.cli ctgov --condition "asthma" --status COMPLETED --max-studies 25
uv run python -m trialsentinel.ingestion.cli pubmed-link --status COMPLETED --limit 25
uv run python -m trialsentinel.ingestion.cli faers --status COMPLETED --limit 25 --max-drugs 5
```

Run the API and request an audit (set `TS_API_KEYS_SHA256` to the SHA-256 hash of your
key first; only the hash is ever stored):

```bash
uv run uvicorn trialsentinel.api.main:app --port 8000
# open http://127.0.0.1:8000/docs, authorize, then POST /v1/audits and poll GET /v1/audits/{id}
```

Production image and stack (no published database ports, API on localhost only):

```bash
docker compose -f compose.prod.yml --env-file .env.prod.local up -d --build
```

## Deployment (AWS)

One EC2 instance runs the production stack with **no inbound ports**: the API is reached
through an AWS Systems Manager port-forwarding tunnel, so there are no SSH keys or public
endpoints. Terraform creates and destroys everything; a separate guardrails stack keeps a
monthly budget alarm. Secrets live in SSM Parameter Store, never in Terraform state or git.
The instance restores the same checksummed data that was evaluated, rather than
re-ingesting from APIs whose content changes.

```powershell
.\scripts\aws\deploy.ps1      # registry + bucket, push image and data, then the instance
.\scripts\aws\teardown.ps1    # destroy everything and check nothing is left
```

A demo costs cents per hour (t3.large) and nothing once destroyed. Runbook and one-time
setup: [`docs/deploy-aws.md`](docs/deploy-aws.md); design:
[ADR 0007](docs/adr/0007-aws-single-instance-deployment.md).

## Engineering practices

- Typed configuration (12-factor), structured JSON logging, Alembic migrations
  with `alembic check` drift detection.
- Pull-request workflow with a protected `main`: CI runs lint, format, and tests
  on every PR.
- Pre-commit hooks pinned through `uv.lock`: ruff, gitleaks, and file hygiene.
- Offline unit tests using mocked transports; no test touches the network or AWS.
- Research hygiene: pre-registration committed before each evaluation run,
  two-annotator labelling with calibration, Wilson confidence intervals, and
  deviations disclosed in the research log rather than corrected silently.

## Limitations

- **Small samples.** The held-out test has 242 claims from 15 trials; each red-team
  round used 6 trials. The confidence intervals above are wide for that reason.
- **White-box red-team.** Payloads were written by the defenders, in one injection
  position. An adaptive attacker who knows rule D's term list was not tested.
- **v4 accuracy.** Verifier v4's effect on accuracy has been estimated offline and on
  clean red-team runs, not on a new labelled test set.
- **Models.** Results use local 7–8B models through Ollama (Llama 3.1 8B drafter, Qwen
  2.5 7B judge). The cloud deployment is configured for Amazon Bedrock, which is a
  different model setup; Bedrock inference is pending enablement on the author's AWS
  account, so cloud audits have not been run yet.
- **Signals, not conclusions.** See responsible use below.

## Roadmap

- [x] **Phase 0:** foundation: toolchain, CI, local infrastructure
- [x] **Phase 1:** ClinicalTrials.gov, PubMed, and openFDA ingestion with provenance
- [x] **Phase 2:** FDAAA 801 rule engine with conservative deadlines
- [ ] Phase 2b: typed results-publication evidence and indication-aware signal filtering
- [x] **Phase 3:** hybrid retrieval: chunking, embeddings, Qdrant dense + sparse search
- [x] **Phase 4:** LangGraph agent with claim-level grounding verification
- [ ] **Phase 5:** memory and a conformal risk-controlled human-review gate
- [x] **Phase 6:** API: async jobs, hashed API keys, durable audit history
- [ ] Phase 6b: OAuth/OIDC authentication (e.g. Cognito) and role-based access
- [x] **Phase 7:** red-teaming against indirect prompt injection, with provenance defences
- [x] **Phase 8:** pre-registered evaluation harness
- [ ] Phase 8b: public benchmark release
- [x] **Phase 9:** observability and AWS deployment via Terraform
- [ ] Phase 9b: deploy from GitHub Actions with OIDC; distributed tracing (OpenTelemetry)
- [ ] Cloud audits on Amazon Bedrock once inference is enabled for the account

## Responsible use

TrialSentinel produces **signals for expert review, not conclusions.** A missing
results posting can have legitimate explanations; a FAERS disproportionality signal
reflects reporting patterns, not causation. Nothing here is medical or legal advice.

## License

[Apache-2.0](LICENSE)
