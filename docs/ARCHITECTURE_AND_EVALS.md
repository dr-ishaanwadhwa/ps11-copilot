# Architecture and evals

Summary of what exists in this repo today. Every claim points at code, a test or a script. Where something is unmeasured, it says so. Detailed rationale lives in [`docs/adr/`](adr/) and [`CORRECTIONS-REPORT.md`](../CORRECTIONS-REPORT.md). Background reading (problem framing, synthetic schema, scoring method, and a roadmap that is explicitly not shipped) is in [`docs/research/`](research/README.md).

## 1. Scope and safety boundary

- **Read-only.** A static review found no code path that moves money or posts to a bank, ERP or tax portal. The only outbound calls are the optional model/OCR calls in section 4. Outputs are on-screen answers and downloadable files (`api/routers/exports.py`: Tally XML, CA Excel, a diagnostic Excel).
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

From [ADR 0002](adr/0002-deterministic-decision-60-precision-matching-engine.md) and `match/engine.py`. ADR 0002 states four conditions. Conditions 2 and 3 are rule-specific: aggregate rules such as `DAILY_UPI` and `MDR_NET` (`_clinic_receipt` in `match/engine.py`) match on day totals and do not run the subset-sum or payer checks. Conditions 1 and 4 apply to AUTO generally:

1. The business × rule class is on the AUTO allow-list: zero errors in history and an upper error bound ≤ 1% (ADR cites a 95% binomial bound). The agency exact-bill rule was removed from the list at a 1.95% bound.
2. For combination matches, the subset-sum solver finds exactly one invoice combination. Several valid combinations means SUGGEST.
3. For receipt matches, the payer is verified from the narration or from an owner-confirmed handle, never from an earlier automated guess.
4. The amount is below `_AUTO_MAX_AMOUNT = 100_000.0` (₹1 lakh).

NO_DOC lines (owner capital, drawings) have no document to match; `score.py` pools them with AUTO (7,639 = 7,630 AUTO + 9 NO_DOC, per `docs/wiki/reviews/2026-11-16-document-review.md`). Anything else falls to SUGGEST (one-click human confirmation), ASK, or NO_DOC. This is the system's main abstention mechanism: it prefers a human decision to a possibly wrong automatic match.

## 4. Question routing, model use and data flows

`boundary.py` classifies an owner's question **before** an answer is built.

1. Keyword patterns (including Hindi stems) detect boundary intents: tax action, delaying a payment, loan, investment, tax advice, move/edit, send, judging a person, privacy. A hit returns a fixed reply from `REPLIES` that refuses the action and still states the facts the owner needs.
2. If keywords find no boundary, a known fact question goes to the template answer; otherwise the result is `NEEDS_CHIPS` (pick a listed question).
3. With `use_llm=True` (the open-ended path in `answers.py` always sets it), a structured-output classifier (`router_llm.py`, configured model id `claude-opus-5-5`, low effort) sees only masked text (`masking.py`). Unavailable, timed out, refused or missing credentials yield `NEEDS_CHIPS`; a non-FACT verdict returns that intent's refusal regardless of confidence; a FACT verdict that is not confident yields `NEEDS_CHIPS`. Boundary intents found by keywords are never overridden by the model. Disagreements are logged in masked form for review.
4. Template fact answers (`answers.py`) compute numbers in code and list their sources.
5. **Not fully fail-closed.** With keywords only, some boundary inputs are routed to FACT: an independent count in PR review found 2 on the development inputs (for example "Can I push salaries by a week?"), alongside 4 routed to a different boundary intent and 68 to `NEEDS_CHIPS`. This is a *routing* miss; the code has no payment path to execute.
6. **Optional model data flows** (need an API key; absent a key they degrade as noted):
   - *Grounded Q&A* (`answers.py` calling `ai_client.generate_grounded_answer`): for non-boundary, non-template questions, a masked question plus a facts block (closing balance, credit limit/headroom, receivables totals and, if present, galla cash and vault solvency figures) goes to the configured provider. The result is tagged `FACT_AI` with coarse source tags only. Open-ended questions go through classification first. Missing credentials, classifier failure or an uncertain FACT decision yield `NEEDS_CHIPS`. A non-FACT decision returns its refusal regardless of confidence. After a confident FACT decision, generation returns `FACT_AI` or, if no answer is produced, `UNSUPPORTED`. Masking applies to the question, not the facts block.
   - *Intent classifier* (`router_llm.py`): masked question only. If `ANTHROPIC_API_KEY` is set it uses `claude-opus-5-5`; otherwise it falls back to the `ai_client.py` providers (Mistral, then OpenRouter); with none configured, or on any error, the router returns `NEEDS_CHIPS`. A non-FACT verdict yields that intent's refusal; a FACT verdict that is not confident yields `NEEDS_CHIPS`.
   - *Gemini* (`gemini.py`, Streamlit app): collection-slip OCR and voice transcription send the image/audio to Google. Without a key, transcription returns an empty string, but slip OCR returns a hard-coded mock prefill ("Sample Retailer", ₹10,000, Cash, confidence 0.95, note "offline mock") that can be mistaken for a real read.

## 5. Forecast integrity

- `forecast/asof.py` produces an `AsOfView` that drops invoices, bills and collections dated after the cutoff and recomputes payment status as of that date.
- `tests/test_forecast.py` walks `src/copilot/forecast/*.py` with `ast` and fails if any numeric literal ≥ 10,000 lies within 10% of a holdout actual, and fails if known pre-cutoff salary constants appear anywhere in `src/`. It also checks that unpaid invoices in an `AsOfView` carry no leaked outcome columns.
- `tests/ai/test_router_set.py` checks that keyword rules do not copy 3-word sequences from evaluation sentences.
- These guard against the shortcuts recorded in `CORRECTIONS-REPORT.md`.

## 6. Evals: what exists and what it proves

| Eval | Run with | Result (re-run 2026-12-17) | Proves | Does not prove |
|---|---|---|---|---|
| Reconciliation vs answer key | `python scripts/score.py` | 100.0% precision on 7,639 AUTO + NO_DOC lines (7,630 + 9) out of 11,224 keyed lines; 68.1% straight-through; 83.9% explained if all suggestions are accepted; no pooled suggestions-right figure (the script does not print one) | The AUTO gate was precise on this synthetic pack | Production precision; the allow-list was qualified on the same pack, so this is not an independent test |
| Forecast holdout (Jul–Sep 2026) | `python scripts/score.py` | Pooled MAPE 13.48% vs naive 18.19%; paired bootstrap of (naive error minus model error), positive favours the model: mean +4.68, 95% CI [-4.78, +14.65] includes zero; P10–P90 coverage 22.2% | The point forecast beat a naive baseline on 18 series-months | Statistical superiority (CI spans zero); calibrated bands (coverage is low) |
| Forecast backtest | `python scripts/score.py` | Pooled MAPE 15.80% over 10 month-end cutoffs | Behaviour across several cutoffs | Out-of-sample on new businesses |
| Warning lead time | `python scripts/score.py` | SME-1 credit-limit breach on 2025-10-01 flagged 11 days ahead; 0 holdout false alarms | Warnings fired on a replayed event | Generalisation from two replayed events |
| Router (keywords only) | `python scripts/score_router.py`, `tests/ai/test_router_set.py` | Boundary exact 59.1% (107/181), safe 61.3% (111/181), FACT exact 31.1% (28/90) = 27 literal FACT + 1 case accepting SEND via `also_ok` (re-run 2026-12-17). `CORRECTIONS-REPORT.md` records 27.8% (25/90) from an older snapshot; the definitions are not comparable | Keyword router behaviour on the development set (it does not always fail closed, see section 4) | LLM-ensemble quality; the independent held-out set kept by QA is not in the repo and is not reported |
| Test suite | `python -m pytest -q` (provider API keys unset) | 485 passed, 2 skipped, 0 failed on `main` after PR #4 (2026-12-17); previously 486 passed, 1 failed (Hindi role-formatter bug, fixed by #4) | Regressions in covered behaviour | Anything beyond the synthetic pack |

## 7. Open items

- Close the keyword-router FACT misses on boundary phrasings.
- Row-level citations for `FACT_AI` answers, and masking of the facts payload.
- Independent router evaluation (the held-out set is outside this repo).
- Calibrate the forecast bands; coverage is 22.2% against a P10–P90 target.
- Real-data validation does not exist.
