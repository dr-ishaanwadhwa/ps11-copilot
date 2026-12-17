# 02 Reconciliation architecture

This page explains the reasoning. For the module-by-module map and the exact gate conditions, see [`../ARCHITECTURE_AND_EVALS.md`](../ARCHITECTURE_AND_EVALS.md) and [ADR 0002](../adr/0002-deterministic-decision-60-precision-matching-engine.md).

## Why rules first, not a learned matcher

Most reconciliation differences in this domain have exact, checkable arithmetic: tax withheld at a fixed percentage of the pre-GST value, a card fee equal to gross minus net, a round-off of a few rupees, a sum of invoices equal to the deposit. A rule gets these exactly right and can show its working line by line. A learned matcher would be approximate on cases a rule solves exactly, and a language model proposing matches could answer differently on the same receipt from one run to the next. Since the product's promise is "every rupee explained, with working shown", rules were chosen and a learned matcher was deliberately not built.

## The pipeline, conceptually

1. **Load and clean.** Read the bank, document and evaluation workbooks, skip duplicate bank lines, and freeze the forecast holdout window.
2. **Integrity.** Check the running balance is continuous; a break means a bank line is missing.
3. **Match.** Run a cascade of rules from the most specific to the most general (bounce reversal, owner capital, clinic daily UPI, card net of fee, cash, exact amount, small round-off, tax-short payment, combination of invoices, part payment). Payer names are read out of the bank narration with fuzzy matching against known parties, plus a memory of handles a person has confirmed.
4. **Tier.** Every line leaves with one of four outcomes (below).
5. **Audit.** A deterministic weekly sample of automatic matches is re-checked; any wrong verdict suspends that rule class until a person requalifies it.
6. **Downstream.** Categorisation, receivables ageing, forecast, and template answers all read the matched data.

## The tier ladder (the abstention policy)

| Tier | Meaning | Who acts |
|---|---|---|
| AUTO | Passed every safety condition; accepted without a human | Nobody (sampled by the audit) |
| SUGGEST | A concrete proposal with its working shown | A person confirms with one action |
| ASK | Not enough evidence to propose; a question is needed | A person answers, and the answer is remembered |
| NO_DOC | Bank movement with no document to match, such as owner capital or drawings | Recorded as such |

### When a line may be AUTO

Two conditions apply to every AUTO line (`_finish` in `match/engine.py`):

- Its business and rule class sit on an allow-list (zero errors in history and a small upper error bound), and the class has not been suspended by an audit miss.
- The amount is under a fixed ceiling (₹1 lakh).

Two further conditions are **rule-specific**, not universal:

- For a combination of invoices, the solver must find exactly one valid combination. Two or more means SUGGEST.
- For an individual receipt matched to a customer's invoices, the payer must come from the narration or an owner-confirmed handle, never from an earlier automated guess.

**Exception: the clinic's aggregate rules.** The clinic business has receipt rules that match a bank line to its daily-collection records (`_clinic_receipt`, `match/engine.py:350-377`). They run no payer check and no combination search, and each uses a different, weaker-than-"exact invoice" test:

- **Daily UPI** (`engine.py:356-359`): a UPI credit is matched to the daily-collection record for the same date if one exists. The code does **not** compare the bank amount with that day's UPI total, so this rule's AUTO status rests on the allow-list, not on an amount check.
- **Card settlement net of fee** (`engine.py:360-365`): the credit must equal, within 0.01, the net-settled card total of **exactly one** of the previous three days; zero or several candidate days means no match from this rule.
- **Cash deposit** (`engine.py:366-376`): the deposit is compared with the sum of cash collected since the previous deposit (or a seven-day default window), and the tier is AUTO only if the difference is under ₹1. But this rule class is **not** on the allow-list (`_AUTO_QUALIFIED`, `engine.py:36-40`), so `_finish` (`engine.py:404-407`) lowers it to SUGGEST. In the current code only the clinic's daily-UPI and card-net rules, plus the distributor's exact-invoice rule, are on the list.

All three still pass through the allow-list, suspension and amount-ceiling checks above.

Everything else falls down the ladder. This is the system's main **abstention mechanism**: when the evidence does not settle the question, it hands the decision to a person instead of picking the likeliest answer.

### Why the allow-list is per business and per rule class

A rule that is flawless for one business's receipts can be unreliable for another's, so the gate looks at the pair. A rule class that failed its bound was removed from the list rather than tuned until it passed.

## Safeguards against self-deception

- **Handle memory learns only from person-confirmed matches**, so one wrong automatic match cannot repeat itself.
- **Forecast integrity tests** fail the build if a forecasting module contains a constant that sits suspiciously close to a holdout actual, and the as-of view drops anything dated after the cutoff.
- **Router tests** check that keyword rules do not copy phrase fragments from evaluation sentences.

## Known weak spots (stated, not hidden)

- Part payments are hard to place on the right invoice, so they are never AUTO.
- Personal-name UPI payments often fall to ASK or SUGGEST.
- The keyword-only question router does not always fail closed (see [page 04](04-scoring-methodology.md)).
- The allow-list was qualified on the same synthetic pack it is scored on, so the precision figure is not an independent test.
