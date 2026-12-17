# Changelog

All notable changes to this project are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).
Releases are tagged as `v<version>` (e.g. `v0.1.0-mvp`).

Entries below are drawn strictly from the repository history: 81 commits on
`main` from 2026-11-04 (`bf6a68c`) to 2026-12-17 (`c097470`), and merged
pull requests #1-#5. Commit hashes refer to `main`; PR numbers refer to
merged pull requests.

## [v0.1.0-mvp] - 2026-12-17

First pilot-stage MVP release. Runs on the bundled synthetic data pack
(`data/`) only; no production-accuracy claim is made (see README.md).

### Added

- MVP scaffold for the SME cash-flow copilot: bank-statement and books loading with dedupe and a frozen Jul-Sep holdout, running-balance continuity checks, deterministic rule-cascade reconciliation engine, categorisation, receivables, template answers, forecast, vault and API under `src/copilot/`, plus the Streamlit app (`bf6a68c`).
- Dual-Plane Sovereign Vault, Total Solvency Engine, and the Decision-60 strict AUTO-matching gate (`7966111`).
- Intent boundary router: keyword gate plus optional LLM classifier on masked text, fail-closed ensemble, privacy masking for router LLM inputs, router test set with week-1 gate and held-out evaluation support (`d8347b7`, `f8e3cc4`, `837aafe`, `d11284d`, `ebfddb6`, `61b6287`).
- 90-day cash forecast: bottom-up inflow/outflow simulation, Monte Carlo balance paths with shortfall warnings, historical backtesting, leakage guards (AsOfView cutoff, `train_before`), and scoring scripts `scripts/score.py` / `scripts/score_router.py` (`61b6287`, `eaaf753`, `5787d90`, `73cb405`, `54f1701`, `e73ffa1`, `deeb3a4`, `88a4449`, `8f20706`, `218f494`).
- Voice copilot, audio briefing, vision slip OCR, live statement/Tally ingestion, daily recovery sheet, salesman slip OCR ingestion and conversational Hindi audio Q&A (`d767b30`, `20355a1`).
- Encrypted sovereign vault (Option 2), collection slips ("parchi") and CA Tally export pack (Option 3) (`deeda23`).
- Role-based screens (owner / accountant / counter staff) with vernacular Hindi mode, 3-step Account Aggregator onboarding wizard, and an owner-only 30/60/90-day balance forecast page with past-date replay check (PR #3, `a0f62c7`; `e6680a2`, `af4f2dd`, `9459d4e`, `6255bba`).
- Multi-provider LLM client (Anthropic, Mistral, OpenRouter) for live intent routing and grounded Q&A (`3739ac0`).
- Docker deployment: `Dockerfile`, `docker-compose.yml`, `.dockerignore` (`3c45944`).
- Documentation: ADR suite, GLOSSARY, product strategy / CIRCLES / competitive matrix, UX audit reports, Next.js + Three.js architecture blueprint, UX prototype preview, flagship README with AI System Card, and `docs/ARCHITECTURE_AND_EVALS.md` (`a1fe224`, `974b44f`, `c14282e`, `51d62ea`, `8b7436e`, `9d2e6bd`, PR #5 `c097470`).
- CI: GitHub Actions checks on PRs and pushes to `main` (Ruff E9 syntax check plus full pytest, external API keys blanked) and weekly Dependabot updates for Actions and pip (PR #4, `b097c7b`).
- MIT `LICENSE` (PR #5, `c097470`).

### Changed

- Streamlit front end redesigned light and multipage, replacing the 7 tabs with `st.navigation` (PR #1, `08d945f`); later the Refined Sidebar "Cash Copilot" theme with motion and speed-ups (PR #2, `698add7`, `6362557`, `c97ccac`); then simpler per-role screens with plainer page names (PR #3, `a0f62c7`).
- Calm SME cockpit: 3-tier progressive disclosure, 1-click WhatsApp chaser, persona-first operating cockpit with fan chart, "Aaj Ka Hisaab" hero, desktop hover tooltips (`af4f2dd`, `e9ad96b`, `19aeba6`, `5f7f30e`, `a53e1bb`, `147d3e7`).
- Architecture refactors: unified business-archetype profiles, decoupled matching/forecasting engine branches, deepened Vault / IntentRouter / CashForecastSimulator / Copilot modules, decluttered cockpit (`4847b37`, `d72d3f2`, `b0f7273`, `cafbc68`, `6710729`).

### Fixed

- Honesty corrections (D68): staff lock replaces Accountant Presentation Mode, records checklist replaces readiness score, cash-limit warnings marked unconfirmed and penalty percentages removed, SFT check reduced to facts only, debt-limitation notice and WhatsApp draft labels (`44b66c4`, `6833293`, `ec8e031`, `dfc92d6`, `94f46c8`).
- Data hygiene: synthetic seed data labelled as demo data, phone numbers sanitized, khata collection assumption parameterized with UI disclosure, day-close collections linked to cash-deposit matching as SUGGEST (`88ba664`, `2d3de64`, `acf3b49`).
- Matching/router hardening: AUTO allow-list restricted strictly to D60-qualified classes, handle memory limited to person-confirmed matches, 2% weekly audit sample with automatic rule suspension on any miss, memorised eval sentences stripped from boundary keyword rules (`2bec6df`, `c1d5945`, `055daf4`, `df5c8e3`).
- Forecast integrity: AsOfView structural cutoff guard (D71), `train_before` on the Categoriser, forecast numbers hidden until rebuilt, AUTO precision computed live, measured forecast reporting restored in app and scoring script (`88a4449`, `8f20706`, `218f494`, `deeb3a4`).
- Ask/demo safety: demo answers no longer crash, invent a number, or show a placeholder (`6c17bc6`); Hindi summary lines built from computed answer numbers (`84eb6cc`); Hindi role-selector formatter fixed so Streamlit matches localized options (PR #4, `b097c7b`).
- App/UI/ops fixes: overview waiting-review counts defined before use with a regression test, font contrast fixes on remote VM, P0/P1 audit remediations (contrast, touch targets, RBAC notices, focus, staging), `copilot_state` fallback permissions and `chown /app` in the Dockerfile, missing dependencies added to `requirements.txt`/`pyproject.toml` (`da4c4bd`, `e847f89`, `2312b26`, `b65a85e`, `76995b2`).
