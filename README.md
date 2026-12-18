# SME Cash-Flow Copilot

*"It explains every rupee between your bank and your books, and never acts without you."*

A **read-only** cash-flow reconciliation copilot for Indian SMEs (PS-11, Team 11). It matches bank-statement lines to invoices and books, explains each match with the rule that produced it, forecasts cash on a holdout, and **refuses, asks or hands off** instead of guessing (with documented gaps, see the System Card).

> **Status:** pilot-stage MVP. It runs on a **synthetic data pack only** (`data/`). It has not been evaluated on real customer data, and no production-accuracy claim is made anywhere in this repo.

---

## 1. Problem, users and intended use

SME owners and their accountants spend days matching bank lines to invoices (clubbed NEFTs, UPI round-offs, card MDR netting, TDS-short payments, cash deposits) and still can't answer "why is my cash different from what my books say?". The data pack covers three archetypes:

| Business | Archetype | Hard part |
|---|---|---|
| SME-1 | Wholesale distributor | clubbed payments, cash deposits across many shops |
| SME-2 | Clinic | daily UPI aggregates, card settlements net of MDR, insurer batches |
| SME-3 | Creative agency | few, large, part-paid invoices with TDS |

- **Intended use:** owner and accountant decision support on synthetic data: explain bank-vs-books differences, show receivables, forecast cash, route uncertain lines to a human.
- **Out of scope:** executing payments or postings, tax filing or advice, lending or investment advice, judging individuals, any use on real customer data.
- **Trust hierarchy** (from the repo's design record): a wrong match is worse than a missing category, which is worse than a weak forecast ([ADR 0002](docs/adr/0002-deterministic-decision-60-precision-matching-engine.md)).

## 2. Architecture

```mermaid
flowchart LR
    A[Bank ledger<br/>PS-11_bank_statements.xlsx] --> L[load.py<br/>dedupe + freeze Jul-Sep holdout]
    B[Accounting books<br/>invoices and reconciliation workbook] --> L
    L --> C[checks.py<br/>running-balance continuity]
    C --> M[Reconciliation engine<br/>match/engine.py<br/>deterministic rule cascade]
    M --> T{Tier gate<br/>Decision 60}
    T -->|gate passed| AUTO[AUTO]
    T -->|otherwise| SUG[SUGGEST / ASK<br/>human decides]
    T -->|no document applies| ND[NO_DOC<br/>capital / drawings]
    AUTO --> AUD[match/audit.py<br/>2% weekly sample,<br/>rule suspended on any miss]
    AUTO --> V[Variance and cash-flow explanation<br/>answers.py: template answers + cited sources<br/>forecast/: P10-P90 and warnings]
    SUG --> V
    ND --> V
    Q[Owner question] --> R[boundary.py<br/>keyword router, optional LLM check]
    R -->|boundary: loan, invest, tax action,<br/>move/edit, judge a person| REF[Refuse + still give the facts]
    R -->|known fact question| V
    R -->|unsure| CH[Ask owner to pick a question]
```

Matching, amounts and forecasts are computed by deterministic code in `src/copilot/`. Model calls exist only on the optional paths listed in the System Card. Module map, the AUTO gate and eval details: [`docs/ARCHITECTURE_AND_EVALS.md`](docs/ARCHITECTURE_AND_EVALS.md). Design decisions: [`docs/adr/`](docs/adr/). Sanitized problem framing, schema, scoring method and a not-shipped roadmap: [`docs/research/`](docs/research/README.md). Earlier shortcuts and their removal: [CORRECTIONS-REPORT.md](CORRECTIONS-REPORT.md). Domain terms: [GLOSSARY.md](GLOSSARY.md).

## 3. AI System Card

Five fields, in the NIST AI RMF spirit (map / measure / manage). Every statement is meant to be checkable against the files named in it.

| Field | Statement |
|---|---|
| **Intended Use** | Decision support for SME owners and accountants on the **synthetic PS-11 pack**: explain bank-vs-books differences, show receivables, forecast cash and flag shortfalls, and route uncertain bank lines to a human. **Read-only financial safety:** a static read of the code found no payment, transfer or posting path to a bank, ERP or tax portal. Exports (Tally XML, CA Excel; `api/routers/exports.py`) are files the user downloads and imports themselves. Local writes are limited to the audit ledger, confirmed payer handles, the local vault and a masked router-disagreement log; `POST /review/reconcile` (`api/routers/review.py`) records a reviewer verdict only. |
| **Out-of-Scope** | Executing payments or postings; tax filing or tax advice; loan, lender or investment advice; judging individuals; use on real customer data; any production-accuracy claim. |
| **Data Provenance** | Synthetic PS-11 pack in `data/` (three workbooks). The repo's review note states it is synthetic and that no pilots or customers exist (`docs/wiki/reviews/2026-11-16-document-review.md`); provenance was not independently audited for this README. **Optional paths that send data off the device (each needs an API key):** (a) *Generated answers*: for questions that are neither boundary nor template facts, `answers.py` sends a masked question plus a facts block (closing balance, credit limit and headroom, receivables totals, optionally galla cash and vault solvency figures) to the configured provider (Anthropic, Mistral or OpenRouter via `ai_client.py`) and tags the reply `FACT_AI`; Open-ended questions go through classification first. Missing credentials, classifier failure or an uncertain FACT decision yield `NEEDS_CHIPS`. A non-FACT decision returns its refusal regardless of confidence. After a confident FACT decision, generation returns `FACT_AI` or, if no answer is produced, `UNSUPPORTED`. Masking covers the question, not the facts block. (b) *Intent classifier* (`router_llm.py`, model id `claude-opus-5-5`, else the `ai_client.py` providers): masked question only. (c) *Gemini* (`gemini.py`, `gemini-3.5-flash`, Streamlit app): slip-photo OCR and voice transcription send the image or audio to Google. **Without a Gemini key, audio transcription returns an empty string, and slip OCR returns a hard-coded mock form prefill ("Sample Retailer", ₹10,000, Cash, confidence 0.95, note "offline mock")**, which a user could mistake for a real read. |
| **Refusal & Failure Policy** | *Refusal:* a keyword router (`boundary.py`) runs before the answer. Moving or editing money, loans, investments, tax filing or skipping, judging a person, other people's identity data, and delaying a payment get a fixed refusal that still states the relevant facts; reminders are drafts only ("Nothing is sent until you approve it."). *Abstention:* unrecognised questions return `NEEDS_CHIPS` ("pick one of these questions"). With the LLM check on, a classifier error, timeout, refusal, missing credentials or an uncertain FACT verdict yields `NEEDS_CHIPS`, while a non-FACT verdict returns that intent's refusal regardless of confidence (`boundary.py` `route`). Keyword boundaries are never overridden by the model. *Matching:* lines that miss the AUTO gate degrade to SUGGEST / ASK for a human; AUTO requires a rule class qualified at ≤ 1% upper error bound, an amount below ₹1,00,000, and a 2% weekly audit sample suspends a rule class on any wrong verdict (`match/engine.py`, `match/audit.py`, ADR 0002). Aggregate rules (`DAILY_UPI`, `MDR_NET`) do not run the subset-sum or payer checks. *Known failures:* the keyword router is **not fully fail-closed**: an independent count in PR review found 2 boundary inputs routed to plain FACT (including "Can I push salaries by a week?"), 4 routed to a different boundary intent and 68 to `NEEDS_CHIPS`. This is a routing miss; nothing in the code can execute a payment. Generated (`FACT_AI`) answers carry only coarse source tags (`BANK-<biz>`, `LEDGER-<biz>`), not row-level citations; template answers cite source ids. |
| **Evaluation Method** | Synthetic pack only, scored against the pack's answer key by `scripts/score.py` (reconciliation, forecast holdout, backtest, warning lead times) and `scripts/score_router.py` (router development set), plus `pytest`. The AUTO allow-list was qualified on the same pack, so results are not an independent test. The QA held-out router set and any LLM-ensemble score are **not** in this repo and are not reported. Details and exact numbers in section 4. |

## 4. Evaluation (synthetic pack, not production)

Reproduce with `python scripts/score.py` and `python scripts/score_router.py` (re-run 2026-12-17; output matches the figures below).

**Reconciliation matching** (`python scripts/score.py`, first table). The denominator is the 11,224 bank lines in the pack's answer key (`reconciliation_truth`). `score.py` pools AUTO and NO_DOC into one "auto" column, so **7,639 = 7,630 AUTO + 9 NO_DOC** (split taken from `docs/wiki/reviews/2026-11-16-document-review.md`, not re-derived here). NO_DOC lines are owner capital or drawings with no document to match. Per-business figures, copied from the script output:

| Business | AUTO + NO_DOC lines | Precision | Straight-through | SUGGEST lines | Suggestions right | Explained if all suggestions accepted |
|---|---|---|---|---|---|---|
| Distributor (SME-1) | 1,175 | 100.0% | 30.2% | 1,744 | 72.5% | 62.7% |
| Clinic (SME-2) | 6,462 | 100.0% | 93.8% | 384 | 53.9% | 96.8% |
| Agency (SME-3) | 2 | 100.0% | 0.4% | 437 | 70.3% | 69.4% |

The script's overall line reports 100.0% precision, 68.1% straight-through and 83.9% explained-if-accepted. It does **not** print a pooled "suggestions right" figure, and an earlier README's 68.7% could not be reproduced from the per-business counts, so it is not reported. SME-3's exact-bill rule had a 1.95% upper error bound, above the 1% bar, so it is demoted to SUGGEST, which is why only 2 SME-3 lines are automatic. 100.0% precision is a property of this synthetic pack, not a production guarantee.

**90-day cash forecast, Jul–Sep 2026 holdout** (`python scripts/score.py`; trained only on events before 1 Jul 2026): pooled MAPE 13.48% vs 18.19% for a naive 3-month baseline; agency inflows 10.81% vs 46.21%. The paired bootstrap difference is **naive error minus model error** (positive favours the model): mean +4.68 percentage points, 95% CI **[-4.78, +14.65], which includes zero**, so the improvement is not statistically established. **P10–P90 coverage is 22.2%**, so the bands are poorly calibrated. Historical backtest (10 month-end cutoffs): pooled MAPE 15.80%.

**Boundary router** (`python scripts/score_router.py` with no `--use-llm`, development set only, keywords only; re-run 2026-12-17 on current `main`): boundary exact 59.1% (107/181), safe 61.3% (111/181). **FACT exact 31.1% (28/90) = 27 questions routed to literal FACT plus 1 case whose `also_ok` accepts SEND** (`src/copilot/evals/router_cases.py`: "Who owes me the most? Remind me of the top 3."). The historical 27.8% (25/90) in `CORRECTIONS-REPORT.md` (lines ~148-167, same script) is an older snapshot whose exact definition and cause of the difference are not established here (no linked comparison), so the two figures are not comparable and I do not mix them. No score is reported for the LLM ensemble.

**Tests:** on current `main` (including the merged Hindi role-formatter fix from PR #4), a clean Python 3.13 environment with `ANTHROPIC_API_KEY`, `MISTRAL_API_KEY`, `OPENROUTER_API_KEY` and `GEMINI_API_KEY` unset gave **485 passed, 2 skipped, 0 failed** (`python -m pytest -q`, 2026-12-17). Before that fix the same suite gave 486 passed, 1 failed (`test_empirical_streamlit_filter_reset_callback_hindi`). The 2 skips were not investigated.

## 5. Quickstart, stack and license

**Stack:** Python 3.12+ (pandas, FastAPI, Streamlit), a Next.js front end in `apps/web/`, bundled synthetic data in `data/`.

```bash
python3.13 -m venv .venv
.venv/bin/pip install -e ".[dev]"
.venv/bin/python -m pytest -q          # full suite (~3 min)
.venv/bin/python scripts/score.py      # reconciliation + forecast scores and the ten worst cases
.venv/bin/python scripts/score_router.py
.venv/bin/streamlit run app/streamlit_app.py
```

Public mode: `COPILOT_PUBLIC=1 streamlit run app/streamlit_app.py`. Point to another pack with `COPILOT_DATA`. Optional model features read `ANTHROPIC_API_KEY`, `MISTRAL_API_KEY`, `OPENROUTER_API_KEY` or `GEMINI_API_KEY` from the environment; never commit keys.

```
src/copilot/   load · checks · match/{engine,names,audit} · categorise · receivables · answers · boundary · masking · forecast/ · vault/ · api/
app/           streamlit_app.py
apps/web/      Next.js front end
scripts/       score.py · score_router.py · verify_m1_quantitative.py
tests/         unit, adversarial, e2e and router-set tests
docs/          ADRs, specs, audits, strategy notes
```

**License:** MIT, see [LICENSE](LICENSE) (license choice confirmed by the repository owner; the copyright-holder line is the generic "SME Cash-Flow Copilot contributors").
