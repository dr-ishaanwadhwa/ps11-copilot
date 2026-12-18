# 01 Problem framing

## The problem in one paragraph

Owners of small Indian businesses see a bank balance every day, but the balance alone does not say who has paid, who has not, or whether next week's salary run is covered. The reason is that bank lines rarely match the documents they relate to. A receipt arrives short because the customer withheld tax at source. A card settlement arrives net of the acquirer's fee. One transfer pays several invoices at once. A UPI payment comes from a person's own name rather than the customer's. When a tool cannot tie the bank to the books, it reports a "short payment", and the owner or their accountant spends hours chasing a customer who may already have paid in full.

## What the product is

A **read-only** copilot that:

1. Explains each bank line against the invoices, bills and collections it relates to, down to the last rupee (tax withheld, fees, round-off, deductions).
2. Sorts what it cannot explain with certainty into a short review queue for a human, rather than guessing.
3. Forecasts cash for the next 90 days with ranges, and warns ahead of a shortfall, naming the few items that would change the picture.
4. Answers plain-language owner questions with numbers computed in code and sources attached.

## Who it is for

| User | What they need |
|---|---|
| Owner or partner | A trustworthy answer to "can I cover this payment, and who should I chase?" |
| Accountant or office staff | A review queue where every suggestion shows its working, so confirming is quick |
| Product team | A view of accuracy, corrections, and boundary behaviour |

The buyer and decision-maker is the owner. The accountant confirms uncertain matches.

## Three business archetypes in the pack

The synthetic pack covers three businesses, labelled SME-1, SME-2 and SME-3. They were chosen because their money moves in different ways:

- **SME-1: a goods distributor.** Many retailer customers, credit terms, cheques, cash deposits, a cash-credit limit.
- **SME-2: a clinic.** Daily takings split across card, UPI and cash, plus insurer-administrator claim batches settled later with deductions.
- **SME-3: a services agency.** Fewer, larger invoices from business clients that deduct tax at source.

## Boundaries the product keeps

These are design constraints, enforced in code and tests, not marketing claims:

- **Read-only.** No code path moves money or posts to a bank, ERP or tax portal. Outputs are on-screen answers and downloadable files.
- **No advice (intended behaviour).** Questions about tax action or advice, loans, investment, delaying a payment, judging a person, or sending something are meant to get a refusal that still states the facts the owner needs. This is a *routing* behaviour, and the keyword-only router does not always achieve it: some boundary phrasings are routed as factual questions (see page 04 and the README). That is distinct from the read-only execution boundary above, which is structural: there is simply no code path that moves money or posts anywhere, so a routing miss cannot execute an action.
- **Abstain over guess.** A wrong automatic match costs more trust than a missing one, so uncertain lines go to a person (see page 02).
- **Numbers from code.** Language models, where used at all, route questions or word answers. They do not compute amounts.

## Trust hierarchy

The design ranks errors: a wrong match is worse than a missing category, which is worse than a weak forecast. That ordering drives where the project spends its precision effort.

## Limits worth stating

Everything here is evaluated on a synthetic pack. The pack's answer key was available while the rules were designed, so the scores demonstrate that the approach is internally consistent, not that it generalises to a real business. [Page 04](04-scoring-methodology.md) spells out what each score does and does not prove.
