# SME Cash-Flow Copilot

*"It explains every rupee between your bank and your books, and never acts without you."*

A **read-only** cash-flow reconciliation copilot for Indian SMEs (PS-11, Team 11). It matches bank-statement lines to invoices and books, explains each match with the rule that produced it, forecasts cash on an honest holdout, and **refuses, asks or hands off** instead of guessing.

> **Status:** pilot-stage MVP. It runs on a **synthetic data pack only** (`data/`). It has not been evaluated on real customer data, and no production-accuracy claim is made anywhere in this repo.

---

## 1. Problem and users

SME owners and their accountants spend days matching bank lines to invoices (clubbed NEFTs, UPI round-offs, card MDR netting, TDS-short payments, cash deposits) and still can't answer "why is my cash different from what my books say?". The data pack covers three archetypes:

| Business | Archetype | Hard part |
|---|---|---|
| SME-1 | Wholesale distributor | clubbed payments, cash deposits across many shops |
| SME-2 | Clinic | daily UPI aggregates, card settlements net of MDR, insurer batches |
| SME-3 | Creative agency | few, large, part-paid invoices with TDS |

**Users:** the owner (cash position, forecast, receivables, questions) and the accountant (review queue, exports). The trust hierarchy comes from the repo's design record: a wrong match is worse than a missing category, which is worse than a weak forecast ([ADR 0002](docs/adr/0002-deterministic-decision-60-precision-matching-engine.md)).

## 2. How it works

```mermaid
flowchart LR
    A[Bank ledger<br/>PS-11_bank_statements.xlsx] --> L[load.py<br/>dedupe + freeze Jul-Sep holdout]
    B[Accounting books<br/>invoices and reconciliation workbook] --> L
    L --> C[checks.py<br/>running-balance continuity]
    C --> M[Reconciliation engine<br/>match/engine.py<br/>deterministic rule cascade]
    M --> T{Tier gate<br/>Decision 60}
    T -->|all conditions met| AUTO[AUTO]
    T -->|otherwise| SUG[SUGGEST / ASK / NO_DOC<br/>human decides]
    AUTO --> AUD[match/audit.py<br/>2% weekly sample,<br/>rule suspended on any miss]
    AUTO --> V[Variance and cash-flow explanation<br/>answers.py: template answers + cited sources<br/>forecast/: P10-P90 and warnings]
    SUG --> V
    Q[Owner question] --> R[boundary.py<br/>fail-closed router]
    R -->|boundary: loan, invest, tax action,<br/>move/edit, judge a person| REF[Refuse + still give the facts]
    R -->|known fact question| V
    R -->|unsure| CH[Ask owner to pick a question]
```

Amounts, matches and forecasts are computed by deterministic code in `src/copilot/`. The only model call in the repo classifies the *intent* of an owner's question (on masked text) and fails closed; it never computes or allocates money (see [ADR 0002](docs/adr/0002-deterministic-decision-60-precision-matching-engine.md) and `src/copilot/router_llm.py`).

## 3. AI System Card

| Field | Statement | Where to verify |
|---|---|---|
| **Purpose** | Explain differences between bank and books; surface receivables, a cash forecast and shortfall warnings for SME owners and accountants. | `src/copilot/` |
| **Safety posture** | **Read-only financial safety.** The code has no payment, transfer or posting path to a bank, ERP or tax portal. Exports (Tally XML, CA Excel) are files the user downloads and imports themselves. The only state the service writes is *local*: an audit ledger of reviewer verdicts and the local vault. `POST /review/reconcile` records a verdict in that ledger; it does not change any books. | `src/copilot/api/routers/`, `match/audit.py`, `vault/` |
| **Refusal behaviour** | A keyword router runs *before* any answer. Moving or editing money, loans, investments, tax filing or skipping, judging a person, other people's identity data, and delaying a payment each get a fixed refusal that still states the relevant facts. Reminder drafts are offered for review: "Nothing is sent until you approve it." | `src/copilot/boundary.py` (`REPLIES`) |
| **Abstention / degradation** | Unrecognised questions return `NEEDS_CHIPS` ("Please pick one of these questions"). If the LLM classifier errors, times out, refuses or is unconfident, the router returns `NEEDS_CHIPS` and never answers on a guess. Matches that miss the AUTO bar degrade to SUGGEST / ASK / NO_DOC for a human. | `boundary.py`, `router_llm.py`, `match/engine.py` |
| **Grounding / citations** | Template answers compute every number in code and attach the source rows (bank line, invoice number, ledger and receivable ids). | `src/copilot/answers.py`, `fmt.py` |
| **Autonomy limit (AUTO)** | A line is AUTO only if its rule class has an empirically qualified error bound ≤ 1%, the invoice set is unique, the payer is verified, and the amount is below ₹1,00,000. A deterministic 2% weekly audit sample suspends a rule class on any wrong verdict. | `match/engine.py`, `match/audit.py`, ADR 0002 |
| **Model use** | Intent classification only, on text with names, GSTIN, PAN, emails/UPI IDs, long digit runs and rupee amounts masked. Configured model id: `claude-opus-5-5` (Anthropic), with Mistral/OpenRouter fallbacks in `ai_client.py`. Keyword routing works with no API key. | `masking.py`, `router_llm.py`, `ai_client.py` |
| **Data** | Synthetic PS-11 data pack in `data/` (three workbooks). The repo describes it as synthetic; its provenance was not independently audited for this README. Do not load real customer data into this MVP. | `data/`, `load.py` |
| **Evaluation** | Synthetic-pack evaluation against the pack's answer keys: reconciliation (11,224 bank lines), a Jul–Sep 2026 forecast holdout with leakage guards, and a boundary-router development set. Numbers below were re-run on 2026-12-17 with `scripts/score.py`. | `scripts/score.py`, `tests/` |
| **Known limits** | See [Known gaps](#known-gaps). Router release-gate numbers on QA's independent held-out set are **not reported here** (unverified). | |
| **Human oversight** | Accountant review queue for non-AUTO lines; owner confirms payer handles; a suspended rule class must be requalified by a team lead. | `app/streamlit_app.py`, `match/audit.py` |

## 4. Measured results (synthetic pack, not production)

Reproduce with `python scripts/score.py` (re-run 2026-12-17; the output matches the figures below).

**Reconciliation matching** (scored against the pack's `reconciliation_truth`, 11,224 bank lines):

| Business | AUTO lines | AUTO precision | Straight-through | Suggestions right | Explained if accepted |
|---|---|---|---|---|---|
| Distributor (SME-1) | 1,175 | 100.0% | 30.2% | 72.5% | 62.7% |
| Clinic (SME-2) | 6,462 | 100.0% | 93.8% | 53.9% | 96.8% |
| Agency (SME-3) | 2 | 100.0% | 0.4% | 70.3% | 69.4% |
| **All** | **7,639** | **100.0%** | **68.1%** | **68.7%** | **83.9%** |

SME-3 has only 2 AUTO lines on purpose: its exact-bill rule had a 1.95% upper error bound, above the 1% bar, so it is demoted to SUGGEST. 100.0% AUTO precision on this AUTO set is a property of the synthetic pack, not a production guarantee.

**90-day cash forecast, Jul–Sep 2026 holdout** (trained only on events before 1 Jul 2026): pooled MAPE 13.48% vs 18.19% for a naive 3-month baseline; agency inflows 10.81% vs 46.21%. The bootstrap CI on the model-vs-naive difference is **[-4.78%, +14.65%] and spans zero**, and **P10–P90 coverage is only 22.2%**, so the uncertainty bands are not well calibrated yet. Historical backtest (10 month-end cutoffs): pooled MAPE 15.80%.

**Boundary router** (development set only, keywords-only mode): boundary exact 59.1% (107/181), safe 61.3% (111/181), FACT exact 31.1% (28/90), re-run with `python scripts/score_router.py` on 2026-12-17 (an earlier README said 27.8%, which no longer reproduces). Unhandled queries fail closed to `NEEDS_CHIPS`. No score is reported here for the LLM ensemble.

**Tests:** in a clean Python 3.13 environment on 2026-12-17, `pytest` gave **486 passed, 1 failed**. The failure is `tests/test_challenger_m4_empirical.py::test_empirical_streamlit_filter_reset_callback_hindi` (`'Owner' is not in list`) and has not been investigated.

## 5. Architecture and evals

[`docs/ARCHITECTURE_AND_EVALS.md`](docs/ARCHITECTURE_AND_EVALS.md) covers the module map, the Decision 60 gate, the forecast leakage guards, and what each eval does and does not prove. Design decisions are in [`docs/adr/`](docs/adr/), an audit of earlier shortcuts is in [CORRECTIONS-REPORT.md](CORRECTIONS-REPORT.md), and domain terms are in [GLOSSARY.md](GLOSSARY.md).

## Run it

```bash
python3.13 -m venv .venv
.venv/bin/pip install -e ".[dev]"
.venv/bin/python -m pytest -q          # full suite (~3 min)
.venv/bin/python scripts/score.py      # scores against the answer keys + the ten worst cases
.venv/bin/streamlit run app/streamlit_app.py
```

Public mode: `COPILOT_PUBLIC=1 streamlit run app/streamlit_app.py`. The data pack is bundled in `data/`, or set `COPILOT_DATA`. Optional LLM routing needs `ANTHROPIC_API_KEY` (or a fallback provider key) in your environment; never commit keys.

## Known gaps

- **Distributor cash deposits (149 lines) go to ASK.** One deposit covers many shops and the pack has no salesman collection slips to match against.
- **Personal-name UPI and cheques (~360 lines) go to ASK or SUGGEST.** The payer can't be read from the narration.
- **Insurer batches are never AUTO.** A batch covers up to 13 claims and the narration can't prove which.
- **Part payments** are always SUGGEST. The earlier MVP README reported the suggested invoice was wrong ~98% of the time; that figure was not re-measured.
- **Forecast calibration:** P10–P90 coverage is 22.2% on holdout, and the gain over naive is not statistically distinguishable from zero.
- **No real-data validation.** Everything above is on a synthetic pack.

## Layout

```
src/copilot/   load · checks · match/{engine,names,audit} · categorise · receivables · answers · boundary · masking · forecast/ · vault/ · api/
app/           streamlit_app.py
apps/web/      Next.js front end
scripts/       score.py · score_router.py · verify_m1_quantitative.py
tests/         unit, adversarial, e2e and router-set tests
docs/          ADRs, specs, audits, strategy notes
```

## License

MIT, see [LICENSE](LICENSE). *Proposed by the preparing agent; pending human approval of the license choice and copyright holder.*
