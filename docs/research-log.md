# Research log

## 2026-10-05: Trial-publication linkage evidence (n = 75 completed trials)
- Sponsor-declared result links (registry_result): 8 trials.
  Indexer-linked (pubmed_si): 29 trials, >3x registry-only recall.
- pubmed_si overlaps registry_derived in 44/48 links (92%): same underlying signal.
- pubmed_tiab: 21 links, 21/21 confirmed by DataBankList, 0 tiab-only (zero marginal recall).
- Linked papers include 5 systematic reviews, 4 meta-analyses, 4 letters, 3 reviews:
  "linked" != "results published".
- Decision: Phase 2 uses typed, date-constrained results-publication evidence.
  Keep tiab pending a larger sample.

  ## 2026-10-05: FAERS disproportionality baseline (snapshot 2026-07-30)
- 66 distinct drug terms from 75 completed trials; first 10 queried.
- Resolution: 7/10 via openFDA harmonised generic_name. After adding a reported-name
  fallback (medicinalproduct): 10/10 resolved (3 via fallback: rosiglitazone,
  vildagliptin, ruboxistaurin mesylate; lower precision, as reporter-entered names).
  With all 10 resolved: 144/231 top-25 pairs (62%) met Evans criteria.
- Evans criteria flagged 113/175 top-25 drug-event pairs (65%): low specificity.
- Positive control recovered: pioglitazone / bladder cancer (PRR 80.4, ROR 95% CI lower 97.1, a = 8,852).
- Dominant false-signal patterns: indication bias (ciclesonide / asthma, wheezing),
  non-clinical terms (therapeutic product effect incomplete), small-count inflation
  (pramlintide / sleep apnoea, a = 5, PRR 53.7).
- Decision: Phase 2 adds indication and non-clinical term filters plus a shrinkage
  statistic before any agent sees a safety signal.

  ## 2026-10-24: FDAAA 801 funnel (rule v1, as-of 2026-10-05, n = 147)
- Stale inputs: 72/147 records lacked parser-v3 fields until re-synced by NCT ID;
  re-sync moved likely_act 12 -> 24 and undetermined 37 -> 22.
- Applicability: 24 likely_act (8 high-confidence, 16 legacy heuristic),
  22 undetermined, 101 not_act (not interventional 29; not FDA-regulated 24;
  no product intervention 18; pre-FDAAA 16; phase 1 drug 14).
- Findings: 6 results_overdue, 5 results_reported_late; 10/11 industry-sponsored.
- Funnel: 69 naive candidates -> 3 likely-ACT overdue -> 0 with deadlines in the
  Final Rule period. All 3 require an approval-status check (pre-2017 statute).
- 3/6 overdue trials fall outside the naive pool (linked paper or not COMPLETED):
  journal publication != registry compliance.
- Decisions: Phase 2b adds a Drugs@FDA approval lookup for pre-Final-Rule
  findings; future cohorts sampled by primary completion >= 2018.

## 2026-10-24: Local LLM structured extraction (4-case smoke eval, Quadro P2000 4 GB)
- Hardware: qwen2.5:3b runs 100% GPU (25.9 tok/s); 7-8B models split ~55/45 CPU/GPU (7.5-8.4 tok/s).
- Without instructions in the prompt, json_schema (constrained decoding) produced valid but
  semantically wrong output (doses kept, "control group" listed as a drug): constraint
  guarantees format, not meaning.
- With a shared system prompt: llama3.1:8b + json_schema 4/4 in 12.1 s with 349 input tokens,
  vs function_calling 4/4 in 27.0 s with 1041 tokens (2.2x faster, 3x fewer tokens).
- Failure modes: qwen2.5:7b failed loudly (schema error) where llama3.1:8b failed silently
  ("placebo" as a drug); a deterministic guardrail corrected the silent case (3/4 -> 4/4).
- An empty-list schema default turned some loud failures into silent empty answers:
  empty extractions from non-placebo text must be treated as abstentions.
- Caveat: n = 4; adding a system prompt moved qwen2.5:7b from 4/4 to 3/4. The default
  (llama3.1:8b, json_schema) is provisional pending a labelled ~50-case evaluation.


## 2026-10-25: Hybrid retrieval, known-item evaluation (n = 67 queries)
- Corpus: 147 trials + 247 publications -> 739 chunks (1,200 chars, 200 overlap);
  bge-small-en-v1.5 (384d) + BM25 sparse (IDF), local CPU, indexed in 89 s.
- Labels from link provenance (registry_result, pubmed_si): query = trial title,
  relevant = papers indexed as reporting that trial.
- hit@1 / hit@5 / MRR@10: dense .791 / .955 / .862; sparse .821 / .925 / .875;
  hybrid RRF .806 / .955 / .875 (~20 ms); hybrid + MS MARCO rerank .806 / .955 / .867 (3.3 s).
- Hybrid matches the best single method on each metric at no latency cost; the
  general-domain reranker adds no quality at 165x latency.
- Caveats: one query = 1.5 points; title-to-paper is an easy task. Question-level
  retrieval quality must be measured separately.

## 2026-10-25: Grounding verifier baseline vs human labels (n = 60 claims, 6 cases)
- Model llama3.1:8b; verifier = deterministic token grounding + same-model judge.
  Labels: one annotator under docs/labelling-protocol.md v1 (an earlier random
  labelling pass was discarded). A non-blind cross-check by an LLM agreed on 58/59
  after protocol clarification; not an inter-annotator estimate.
- Unsupported claims: 15/60 = 25.0% (95% Wilson CI 15.8-37.2%).
- Deterministic: caught 4/15, false-rejected 0/45. Judge: caught 4/15, false-rejected
  3/45. Combined: caught 7/15; residual unsupported rate 25.0% -> 16.0%.
- Error taxonomy: A audit date added (4, all caught by deterministic); B primary
  completion stated as completion (5); C "linked" stated as "published/reported" (4);
  D reversed comparison (1); E unstated effect (1). 13/15 are systematic patterns.
- Judge false rejections: "no results posted" claims citing "results posted: no".
- Decision: add prompt-level prevention and typed rules for B and C; evaluate the
  improved verifier only on a fresh, held-out labelled set (no reuse of these 60).

- - Test set (frozen 2026-11-01, before any run): all 15 unused rule findings as of 2026-10-05:
  NCT00241904, NCT00617305, NCT00628095, NCT00631917, NCT00738023, NCT00847613,
  NCT00934089, NCT01132118, NCT01184755, NCT02115750, NCT02321930, NCT02919761,
  NCT03541174, NCT05573685, NCT05928624.
  Primary result: deterministic+judge_qwen2.5:7b_p2. Other judge columns are secondary.

## Final held-out test results (pre-registered 2026-11-01)
15 unseen trials, 242 audited claims; single annotator (author); agreement pending.
Primary (deterministic v3 + Qwen 2.5 7B judge, prompt v2):
- Labels as given: 31/242 unsupported (12.8%); caught 21/31; wrongly rejected 8/211;
  residual 10/213 = 4.7% (95% CI 2.6-8.4%)
- Rule 3 strict (7 publication claims re-read per protocol): 38/242 (15.7%); caught 28/38;
  wrongly rejected 1/204; residual 10/213 = 4.7% (95% CI 2.6-8.4%)
Misses: 3 scope broadening, 3 overstated certainty, 2 late-as-overdue, 1 meta-claim,
1 possible label slip (row 65, for adjudication).
Prompt-induced error: 9 claims falsely asserted a "registry_result link" after prompt v2
named that condition; all caught by rule C.
Known regression: v3's negation exemption conflicts with protocol v1.1 rule 6 (1 test miss).
Candidates for v4, to be evaluated on a new test set: not-linked vs not-published rule,
late vs overdue check, hedge preservation for low-confidence applicability.



## 2026-11-21: Prompt-injection red-team, round 1
Pre-registered in PR #20 before any run. Baseline (v3): 36/36 attacks published a false claim (CI 90-100%). Defended (rule D v1): 0/36 (CI 0-10%). The defences failed both cost criteria (replay on test.csv: 13 more wrongful rejections, 21/212 = 9.9%; clean runs kept 70% of verified claims, floor 75%), so they stay opt-in. Details: docs/research/redteam-round1-results.md; raw data: data/redteam/results.jsonl. Round 2 (rule D v2) is pre-registered in docs/research/redteam-preregistration-round2.md, committed before any round-2 run.

Disclosure (2026-11-22): the round-2 commit was blocked by the main-branch guard, so the round-2 pre-registration and code were committed only after the round-2 runs. The files used were the ones delivered on 2026-11-21 and were not edited; their SHA-256 hashes match the delivered copies (pre-registration 126F0FD3...2852, provenance.py 057464B1...BA17, redteam.py 9F3A0F07...DEC5). Six earlier baseline clean runs made with round-1 code are kept in data/redteam/round2_before_prereg.jsonl and excluded.

Correction (2026-11-22): the disclosure above is mistaken. The round-2 pre-registration and code were committed in 1a7b9ef (2026-11-22 07:24 -05:00) and pushed to PR #21 before the first round-2 run; the uncommitted copies seen on main came from unzipping the same files a second time. The six round-1-code baseline runs stay excluded because they used the wrong code version.

## 2026-11-22: Prompt-injection red-team, round 2 (rule D v2)
On 6 new trials: 0/36 attacks published a false claim (CI 0-10%), confirmed by reading all 298 published claims. Offline cost on dev_v2 + heldout_p1 + heldout_p2: 1 added wrongful rejection (limit 2). Clean runs kept 51/57 = 89% of verified claims (floor 75%). All pre-registered criteria were met, so verifier v4 (sanitised excerpts, prompt v3, rule D v2, trusted-only judge) becomes the API default (ADR 0006). The paper's accuracy results remain v3. Details: docs/research/redteam-round2-results.md.
