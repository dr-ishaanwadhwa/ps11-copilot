# 04 Scoring methodology

How the repository scores itself. The code is in `src/copilot/score.py` (matching), `scripts/score.py` (matching plus forecast reports) and `scripts/score_router.py` (question router). All figures below are from running those scripts on `main` on 2026-12-17 and should reproduce.

```bash
python scripts/score.py          # matching, forecast holdout, backtests, warning lead times
python scripts/score_router.py   # keyword router on the development set
```

## 1. Reconciliation matching

### What counts as correct

For each bank line in the answer key, the key defines the **set of documents** it pays. A prediction is correct only if:

- its tier is AUTO, SUGGEST or NO_DOC, and
- the predicted document set is **exactly equal** to the key's set. For no-document lines the predicted set must be empty.

A line the matcher leaves ASK or unmatched is never correct. There is no partial credit for matching two of three invoices.

A prediction at AUTO or SUGGEST on a bank line that the key does not contain is counted separately as a **false positive outside the key**.

### Why the key's line count is 11,224

The scorer groups the key by bank line (`txn_id`), because one line can have many key rows. That gives 11,224 distinct bank lines.

### Reported measures

| Measure | Definition |
|---|---|
| AUTO precision | Share correct among lines in the AUTO tier plus NO_DOC (the scorer pools these two) |
| Straight-through % | Keyed lines that are AUTO or NO_DOC **and** correct, over all keyed lines |
| Explained if suggestions accepted % | Keyed lines that are correct in any of AUTO, SUGGEST or NO_DOC, over all keyed lines |
| Suggest right % | Share correct among SUGGEST lines (per business only; no pooled figure is printed) |
| ASK / unmatched | Counts of keyed lines left for a person |
| Ten worst cases | Wrong AUTO matches first, then the largest wrong SUGGEST matches by amount |

AUTO precision is the primary measure; coverage is secondary. This follows the trust hierarchy: a wrong automatic match is the most expensive error.

### Reproduced results

| Business | Keyed lines | AUTO + NO_DOC | AUTO precision | Straight-through | SUGGEST | Suggest right | ASK | Unmatched | Explained if accepted |
|---|---|---|---|---|---|---|---|---|---|
| SME-1 | 3,893 | 1,175 | 100.0% | 30.2% | 1,744 | 72.5% | 619 | 355 | 62.7% |
| SME-2 | 6,886 | 6,462 | 100.0% | 93.8% | 384 | 53.9% | 39 | 1 | 96.8% |
| SME-3 | 445 | 2 | 100.0% | 0.4% | 437 | 70.3% | 6 | 0 | 69.4% |
| **All** | **11,224** | **7,639** | **100.0%** | **68.1%** | | | | | **83.9%** |

False positives outside the key: 0.

**Reading these honestly.** The allow-list that decides AUTO was qualified on the same synthetic pack the score is computed on, so 100% precision shows the gate is internally consistent, not that it would hold on a real business. SME-1 and SME-3 send most lines to people by design; the high figure for SME-2 comes largely from its two allow-listed daily-takings rules (daily UPI, which matches on date, and card settlement net of fee), which do not depend on payer identity (see page 02). The scorer itself only compares predicted and keyed document sets; it does not distinguish rule types.

## 2. Forecast

### Holdout

The forecast is built from data dated before the holdout window (Jul to Sep 2026) and scored against the actual monthly inflows and outflows for each business (18 series-months).

- **MAPE** (mean absolute percentage error) of the median forecast, against a **naive baseline** equal to the previous three months' average.
- A **paired bootstrap** on (naive error minus model error); a positive mean favours the model.
- **P10 to P90 coverage**: the share of actuals that fall inside the forecast's 10th to 90th percentile band.

| Result | Value |
|---|---|
| Pooled holdout MAPE | 13.48% (naive 18.19%) |
| Agency inflow MAPE | 10.81% (naive 46.21%) |
| Bootstrap mean difference | +4.68 points, 95% CI [-4.78, +14.65] |
| P10 to P90 coverage | 22.2% |

The confidence interval includes zero, so this does **not** establish that the model beats the baseline statistically. Coverage of 22.2% against a nominal 80% means the bands are far too narrow; the point forecast is more trustworthy than its range.

### Backtests

Because no business crosses a warning threshold during the holdout, the holdout alone cannot test the warning feature. The methodology therefore adds **backtests**: ten month-end cutoffs (Jun 2025 to Mar 2026), each forecast using only data before its own cutoff. Pooled backtest MAPE is 15.80% (SME-1 18.85%, SME-2 9.96%, SME-3 18.59%).

### Warning lead time

Warnings fire on three triggers: projected credit-limit headroom, projected balance on salary day, and an owner-set floor. The replay measures how many days before a historical breach the warning first fired, and counts false alarms in the holdout. Reproduced: one credit-limit breach flagged 11 days ahead and another 3 days ahead; 0 holdout false alarms. That is two replayed events, so it shows the mechanism works, not that lead time generalises.

## 3. Question router

The router classifies an owner's question before any answer is built: either a factual question, or one of nine boundary intents (delaying a payment, loan, investment, tax action, tax advice, move or edit, send, judging a person, privacy). Each case has an expected intent; **exact** means the router's intent equals the expected one (or one the case lists as also acceptable), and **safe** is looser for boundary cases only: any boundary intent counts, since the user still gets a refusal. For FACT cases, safe equals exact. The script's release gate, applied to a held-out file when one is supplied, requires boundary exact of 100% and FACT exact of at least 98%.

On the development set with keyword rules only (no model):

| Group | Cases | Exact | Safe |
|---|---|---|---|
| All boundary | 181 | 59.1% (107) | 61.3% (111) |
| FACT | 90 | **31.1% (28/90)** | 31.1% |

The 28 FACT hits are 27 questions routed to the literal FACT intent plus one case whose expectation also accepts SEND. These figures describe the keyword router on a development set the rules were written against; they are not the gate, and they do not describe the model-assisted router, for which this repo reports no score. The independent held-out set is kept outside this repository, so it is not reported here.

## 4. What each score proves and does not

| Score | Proves | Does not prove |
|---|---|---|
| Matching precision and coverage | The gate was precise on this synthetic pack | Production precision; independence from the pack the gate was qualified on |
| Holdout MAPE | The point forecast beat a naive baseline on 18 series-months | Statistical superiority; calibrated bands |
| Backtest MAPE | Behaviour across several cutoffs | Behaviour on new businesses |
| Warning lead time | The warning fired on replayed events | Generalisation from two events |
| Router (keywords) | Keyword behaviour on the development set | Model-assisted quality; held-out quality |
