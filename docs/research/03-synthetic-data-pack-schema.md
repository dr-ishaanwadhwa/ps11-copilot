# 03 Synthetic data-pack schema

The copilot runs on a **synthetic** pack in `data/` (three Excel workbooks). It describes fictional businesses; no real organisation's customers, staff, transactions or identifiers are in it, and this page contains none of its row values. Field names, types and shapes below come from the loader (`src/copilot/load.py`) and from reading the workbook headers.

## Provenance and generation

The pack was supplied with the challenge this project answers, with a notice in each workbook's README sheet that the data is generated. The generator is not part of this repository, so how individual values were drawn is **not documented here and not reproducible from this repo**. What can be said from the files themselves:

- Three businesses, labelled `SME-1`, `SME-2`, `SME-3`, over Apr 2025 to Sep 2026.
- Identifier-like fields (GSTIN and similar) are in a valid-looking but fake format.
- Several data-quality problems were planted on purpose (list at the end), so a matcher has realistic traps to handle.
- An answer key (`reconciliation_truth`, `category_labels`) ships with the pack. In the code, only `score.py` reads these keys.

## Workbook 1: bank statements

| Sheet | Rows | Fields (type) |
|---|---|---|
| `bank_transactions` | 13,371 raw (duplicates skipped on load) | `business_id` (text), `txn_id` (text, `TXN-` plus digits), `txn_date` (date), `narration` (free text), `channel` (text enum), `debit_inr`, `credit_inr`, `balance_inr` (float), `is_forecast_holdout` (bool) |
| `category_labels` | 13,359 | `txn_id`, `business_id`, `true_category` (answer key), `true_counterparty` (answer key), `category_bookkeeper` (a noisy baseline label) |
| `category_taxonomy` | 28 | `category`, `definition` |
| `businesses` | 3 | `business_id`, display name, city, state, type, tax-id field, account description (includes a credit limit for the one business that has one), opening balance, owner/partner, staff count, a prose description of how money moves |

`channel` takes these values: UPI, NEFT, IMPS, CHQ, CARD, POS_SETTLEMENT, CASH, RTGS, BBPS, NETBANKING, NACH, CHARGES.

The loader derives `amount = credit_inr - debit_inr` and keeps file order in `seq`.

## Workbook 2: documents and the reconciliation answer key

| Sheet | Rows | Fields (type) |
|---|---|---|
| `sales_invoices` | 6,438 | `business_id`, `invoice_no` (text, series-prefix/financial-year/serial shape), `invoice_date`, `customer_name`, `customer_gstin` (15-char fake format, blank if unregistered), `place_of_supply`, `hsn_sac` (int), `description`, `gst_rate` (int %), `taxable_value`, `cgst`, `sgst`, `igst`, `invoice_total`, `tds_applicable` (bool), `due_date`, `status_as_of_30sep2026` (enum), `amount_received`, `tds_deducted_by_customer`, `disallowed_amount`, `last_payment_date` |
| `purchase_bills` | 643 | `business_id`, `bill_no`, `bill_date`, `supplier_name`, `supplier_gstin`, `hsn_sac`, `gst_rate`, `taxable_value`, `cgst`, `sgst`, `igst`, `bill_total`, `tds_deducted_by_us`, `due_date`, `paid_date`, `payment_status` (PAID or UNPAID) |
| `daily_collections` | 470 (clinic only) | `business_id`, `collection_id`, `date`, `patients_seen`, `card_gross`, `card_mdr`, `card_net_settled`, `upi_count`, `upi_amount`, `cash_collected`, `tpa_claims_raised`, `tpa_claim_value` |
| `parties` | 144 | `business_id`, `party_name`, `party_type`, tax-id field, `credit_days`, `city` |
| `reconciliation_truth` | 13,789 | `txn_id`, `business_id`, `document_type`, `document_id`, `amount_applied`, `tds_amount`, `short_or_deduction_amount`, `match_type` |

For insurer-administrator claims, `sales_invoices` carries claims rather than invoices, and `status_as_of_30sep2026` uses a different value set (settled, settled with deduction, pending, rejected).

### The answer key's shape

`reconciliation_truth` has one row per (bank line, linked document). A bank line that pays three invoices has three rows. `document_type` is one of SALES_INVOICE, PURCHASE_BILL, TPA_CLAIM, DAILY_COLLECTION or NONE. `match_type` names the reason the amounts relate as they do:

| match_type | Rows | Plain meaning |
|---|---|---|
| DAILY_UPI | 5,991 | A day's UPI takings (clinic) |
| EXACT | 2,706 | One document, exact amount |
| CLUBBED | 1,532 | One payment settles several documents |
| CASH_DEPOSIT_CLUBBED | 1,010 | A cash deposit covering several documents |
| TPA_BATCH_TDS | 774 | Insurer batch net of tax withheld |
| MDR_NET | 469 | Card settlement net of acquirer fee |
| TDS_SHORT | 335 | Receipt short by tax withheld at source |
| TPA_BATCH_TDS_DISALLOWANCE | 328 | Insurer batch net of tax and a refused amount |
| PARTIAL | 322 | Part payment |
| SHORT_PAID_ROUNDOFF | 233 | Small round-off difference |
| CLUBBED_TDS | 45 | Several documents, with tax withheld |
| BOUNCED | 35 | Credit later reversed |
| NO_DOCUMENT | 9 | No document exists (owner capital or drawings) |

(Row counts are counts of key rows, not of bank lines; the scorer's denominator of 11,224 is distinct bank lines.)

## Workbook 3: evaluation

| Sheet | Rows | Fields (type) |
|---|---|---|
| `owner_questions` | 67 | `question_id`, `business_id`, `question`, `gold_answer_or_expected_behaviour`, `question_type` |
| `monthly_cash_actuals` | 54 | `business_id`, `month`, `inflows_inr`, `outflows_inr`, `net_cash_flow_inr`, `closing_balance_inr`, `min_balance_inr`, `transactions`, `is_forecast_holdout` (bool) |
| `admin_time_log` | 1,170 | `business_id`, `week_starting`, `task`, `hours`, `done_by` |

The forecast holdout is the Jul to Sep 2026 window; `load.training_view` returns only bank lines before it.

## Deliberate data-quality traps

- Invoices dated before the bank data begins are opening receivables.
- One invoice number appears twice with different dates (a data-entry error).
- A small number of invoices to registered customers lack the customer's tax id.
- Invoice customer names rarely equal bank narrations; UPI payments often come from an individual's personal name.
- Cash deposits and insurer settlements each pay many documents at once; card settlements arrive net of fee on the next working day.
- Duplicate bank lines exist in the raw sheet (skipped on load).

## Reproducing the counts

```python
from copilot.load import load_pack
pack = load_pack()
print(len(pack.bank), pack.duplicates_skipped, len(pack.truth))
```
