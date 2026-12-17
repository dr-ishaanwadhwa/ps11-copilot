# Architecture and evals

Summary of what exists in this repo today. Every claim points at code, a test or a script. Where something is unmeasured, it says so. Detailed rationale lives in [`docs/adr/`](adr/) and [`CORRECTIONS-REPORT.md`](../CORRECTIONS-REPORT.md).

## 1. Scope and safety boundary

- **Read-only.** There is no code path that moves money or posts to a bank, ERP or tax portal. Outputs are on-screen answers and downloadable files (`api/routers/exports.py`: Tally XML, CA Excel, a diagnostic Excel).
- **Local state only.** Writes are limited to the audit ledger (`match/audit.py`, under `COPILOT_STATE_DIR`), confirmed payer handles, the local vault (`vault/`) and a router-disagreement log of *masked* questions (`boundary.py`). `POST /review/reconcile` appends a reviewer verdict to the audit ledger and returns an audit hash; it changes no books.
- **Synthetic data only.** `data/` holds three workbooks (bank statements, invoices and reconciliation, an evaluation workbook) that the repo describes as the synthetic PS-11 pack.

## 2. Pipeline

| Stage | Module | What it does |
|---|---|---|
| Load | `load.py` | Reads the three workbooks, skips duplicate lines, freezes the Jul–Sep 2026 holdout. |
| Integrity | `checks.py` | Running-balance continuity check, which catches missing bank lines. |
| Match | `match/engine.py`, `match/names.py` | Rule cascade (bounce reversal, owner capital, clinic daily UPI / card net of MDR / cash, exact, round-off under ₹100, subset-sum combination search with a uniqueness test, part payment). Payer names are read from narrations with fuzzy party matching and confirmed-handle memory. |
| Tier | `match/engine.py` | AUTO · SUGGEST · ASK · NO_DOC. |
| Audit | `match/audit.py` | Deterministic 2% weekly sample of AUTO lines (at least one per class); any wrong verdict suspends that rule class until a team lead requalifies it. |
| Categorise | `categorise.py` | Payee memory plus rule-based categories. |
| Receivables | `receivables.py` | Open items by customer and age; TDS-short payments count as paid. |
| Forecast | `forecast/` | `asof.py` builds a time-cut view of the data; `engine.py` simulates cash bottom-up; `warnings.py` raises shortfall warnings; `backtest.py` replays month-end cutoffs. |
| Answer | `answers.py`, `fmt.py` | Template answers; numbers computed and formatted in code; sources attached. |
| Boundary | `boundary.py`, `masking.py`, `router_llm.py`, `ai_client.py` | See section 4. |
| Surface | `api/` (FastAPI), `app/streamlit_app.py`, `apps/web/` (Next.js) | Overview, review queue, receivables, forecast, copilot Q&A, exports. |

## 3. Decision 60: when a match may be AUTO

From [ADR 0002](adr/0002-deterministic-decision-60-precision-matching-engine.md) and `match/engine.py`. All of these must hold:

1. The business × rule class is on the AUTO allow-list: zero errors in history and an upper error bound ≤ 1% (ADR cites a 95% binomial bound). The agency exact-bill rule was removed from the list at a 1.95% bound.
2. The subset-sum solver finds exactly one invoice combination. Several valid combinations means SUGGEST.
3. The payer is verified from the narration or from an owner-confirmed handle, never from an earlier automated guess.
4. The amount is below `_AUTO_MAX_AMOUNT = 100_000.0` (₹1 lakh).

Anything else falls to SUGGEST (one-click human confirmation), ASK, or NO_DOC. This is the system's main abstention mechanism: it prefers a human decision to a possibly wrong automatic match.

## 4. Question routing (refuse, cite, degrade)

`boundary.py` classifies an owner's question **before** an answer is built.

1. Keyword patterns (including Hindi stems) detect boundary intents: tax action, delaying a payment, loan, investment, tax advice, move/edit, send, judging a person, privacy. A hit returns a fixed reply from `REPLIES` that refuses the action and still states the facts the owner needs.
2. If keywords find no boundary, a known fact question goes to the template answer; otherwise the result is `NEEDS_CHIPS` (pick a listed question).
3. With `use_llm=True`, a structured-output classifier (`router_llm.py`, configured model id `claude-opus-5-5`, low effort) sees only masked text (`masking.py`). Unavailable, timed out, refused, non-FACT-but-unsure, or unconfident results all become `NEEDS_CHIPS`. Boundary intents found by keywords are never overridden by the model. Disagreements are logged in masked form for review.
4. Fact answers (`answers.py`) are templates whose numbers come from ledger computations and which list their sources.

## 5. Forecast integrity

- `forecast/asof.py` produces an `AsOfView` that drops invoices, bills and collections dated after the cutoff and recomputes payment status as of that date.
- `tests/test_forecast.py` walks `src/copilot/forecast/*.py` with `ast` and fails if any numeric literal ≥ 10,000 lies within 10% of a holdout actual, and fails if known pre-cutoff salary constants appear anywhere in `src/`. It also checks that unpaid invoices in an `AsOfView` carry no leaked outcome columns.
- `tests/ai/test_router_set.py` checks that keyword rules do not copy 3-word sequences from evaluation sentences.
- These guard against the shortcuts recorded in `CORRECTIONS-REPORT.md`.

## 6. Evals: what exists and what it proves

| Eval | Run with | Result (re-run 2026-12-17) | Proves | Does not prove |
|---|---|---|---|---|
| Reconciliation vs answer key | `python scripts/score.py` | 100.0% AUTO precision on 7,639 AUTO lines of 11,224; 68.1% straight-through; 83.9% explained if all suggestions are accepted | The AUTO gate was precise on this synthetic pack | Production precision; the allow-list was qualified on the same pack, so this is not an independent test |
| Forecast holdout (Jul–Sep 2026) | `python scripts/score.py` | Pooled MAPE 13.48% vs naive 18.19%; bootstrap CI of the difference [-4.78%, +14.65%]; P10–P90 coverage 22.2% | The point forecast beat a naive baseline on 18 series-months | Statistical superiority (CI spans zero); calibrated bands (coverage is low) |
| Forecast backtest | `python scripts/score.py` | Pooled MAPE 15.80% over 10 month-end cutoffs | Behaviour across several cutoffs | Out-of-sample on new businesses |
| Warning lead time | `python scripts/score.py` | SME-1 credit-limit breach on 2025-10-01 flagged 11 days ahead; 0 holdout false alarms | Warnings fired on a replayed event | Generalisation from two replayed events |
| Router (keywords only) | `python scripts/score_router.py`, `tests/ai/test_router_set.py` | Boundary exact 59.1% (107/181), safe 61.3% (111/181), FACT exact 31.1% (28/90). The earlier README and `CORRECTIONS-REPORT.md` say 27.8% (25/90); that no longer reproduces | Keyword router fails closed on the development set | LLM-ensemble quality; the independent held-out set kept by QA is not in the repo and is not reported |
| Test suite | `python -m pytest -q` | 486 passed, 1 failed (`test_empirical_streamlit_filter_reset_callback_hindi`, not investigated) | Regressions in covered behaviour | Anything beyond the synthetic pack |

## 7. Open items

- Investigate the one failing Streamlit/Hindi test.
- Independent router evaluation (the held-out set is outside this repo).
- Calibrate the forecast bands; coverage is 22.2% against a P10–P90 target.
- Real-data validation does not exist.
