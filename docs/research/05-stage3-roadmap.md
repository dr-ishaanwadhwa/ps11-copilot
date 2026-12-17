# 05 Stage 3 product roadmap (plan only, not shipped)

> **Status: roadmap.** This page lists work that was planned after the first working version. It is an intent, not a description of the repository. Some items may be partly present in code and some are not started; for what exists today, read [`../ARCHITECTURE_AND_EVALS.md`](../ARCHITECTURE_AND_EVALS.md). No item here carries a delivery date, a score, or a promise. Targets below are design goals, not results.

## Guiding rule

Safety over autonomy. The product is not meant to act on its own: every step that touches an owner's decisions keeps a person in the loop, and the read-only boundary never relaxes.

## Themes

### 1. Close the coverage gap by asking the right person

Lines the rules cannot explain are the main source of unexplained cash. The plan is to turn each one into a single, plain question for the person who would know (owner, office staff, or a salesperson), largest rupee amounts first, with a daily cap per person so nobody is flooded, and every answer remembered so the same payer is never asked twice. The accountant confirms each resulting posting with one action. Answers from people are reported **separately** from rule-based results, so the headline score never mixes the two.

### 2. Cash day-close

A short end-of-day flow for cash businesses: collected, spent on site, deposited, counted. Differences are listed "to check" in neutral wording, never as an accusation. For the distributor, salesperson collections per shop would let bank cash deposits be matched to what was collected since the last deposit.

### 3. Better handling of the hard cases

- Part payments with no identifying rule are posted **on account** (customer credited, no invoice chosen), rather than guessed onto the oldest invoice.
- Insurer batches use settlement dates to choose the claim set, staying SUGGEST without a remittance advice.
- Advances held unapplied until a person confirms.

### 4. Ask in two languages

Owner questions answered in English and Hindi with identical numbers, Indian digit grouping and an automated parity test. Native review of the Hindi copy before it is switched on.

### 5. Forecast follow-through

A "track record" view (what was forecast last month against what happened), calibration of the forecast ranges (the current bands are too narrow; see [page 04](04-scoring-methodology.md)), and an as-of date on every number, with warnings suppressed when data goes stale.

### 6. Accountant support

A monthly GST and tax-withheld summary for the owner's accountant, task prompts for supplier debits with no bill, and reminder drafts per customer. Reminders are drafts only; nothing is sent by the product.

### 7. AI layer, under the same gate

Where models appear, they route, word, or summarise; they do not compute or decide.

- A model-assisted question router, failing closed with the keyword rules.
- A tool-backed chat assistant over a shared **read-only** tool layer.
- An investigation mode ("why is cash short in week six?"), a month-end assistant, and a nightly evaluator for the product team.
- Local scoring models (for example a payer ranker) may rank suggestions, but a score can never auto-accept except through the same strict AUTO gate described on [page 02](02-reconciliation-architecture.md).
- Names masked before any model call, and a number-fidelity check on any model-worded answer.

### 8. Usability testing

A small moderated study with owners and one accountant, a time-saved estimate, boundary tests, and a corrections session, with the rule that if fewer participants are tested than planned, the report says so and does not extrapolate.

## Later (after a pilot)

Simulated consent-based bank-data access, an opt-in messaging briefing, learning from corrections with a preview, tax-credit statement import, multiple bank accounts with internal transfers, and reading a ledger tool through its export interface.

## Principal risks the plan names

- A rule class that passes on synthetic data could fail on real data. Mitigation: the weekly audit, suspension on any miss, and re-choosing the allow-list per business on its own history.
- Owners tiring of questions; mitigated by caps, ordering by value, and remembering answers.
- A person explaining an item wrongly; mitigated by the accountant's confirmation and by measuring owner accuracy in testing.
- Review load growing as more lines go to people; mitigated by sorting by amount and one-action confirmation that still shows its working, never a blind bulk accept.
- Boundary breaches by paraphrase; mitigated by a growing paraphrase test set.
