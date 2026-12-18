# Research notes (sanitized)

These pages summarise the problem framing, design reasoning and evaluation method behind the copilot. They are written for this repository from scratch and contain no real business, person, or account data: everything the copilot is run on is the synthetic PS-11 pack in `data/`.

| Page | What it covers |
|---|---|
| [01 Problem framing](01-problem-framing.md) | Who the product is for, the problem, and the boundaries the product keeps |
| [02 Reconciliation architecture](02-reconciliation-architecture.md) | Why matching is rules-first, the tier ladder, and the abstention policy |
| [03 Synthetic data-pack schema](03-synthetic-data-pack-schema.md) | Workbooks, sheets, field names and types, and what the pack does and does not tell you |
| [04 Scoring methodology](04-scoring-methodology.md) | How `scripts/score.py` and `scripts/score_router.py` score, with figures this repo reproduces |
| [05 Stage 3 roadmap (not shipped)](05-stage3-roadmap.md) | A forward-looking plan. Nothing on that page is a claim about shipped behaviour |

## How to read these pages

- **What exists today** is described in [`../ARCHITECTURE_AND_EVALS.md`](../ARCHITECTURE_AND_EVALS.md). If a page here and that file disagree about shipped behaviour, that file and the code win.
- **Numbers.** Every figure on these pages was produced by running the scripts in this repository (dated 2026-12-17 on `main`). Rerun them to check. No figure was carried over from any other source.
- **Synthetic only.** No pilot, customer or real record is involved, and none of these pages claims real-world performance.

## Sanitization

This folder is checked by [`scripts/leak_scan.sh`](../../scripts/leak_scan.sh), which flags email, phone, GSTIN, PAN, IFSC, UPI-handle, long-digit (account-like), secret-like and URL patterns, plus an optional private denylist supplied through the environment (never committed). Run it before changing anything here:

```bash
bash scripts/leak_scan.sh
```
