# TRACK — SmartSpend AI deliverables

Status: `[ ]` todo · `[~]` code written, waiting for the run + tests on the laptop · `[x]` done (tests pass, test log filled, user approved)

**2026-12-09:** Full 30% code delivered (backend, migration, tests, ML training, Flutter wiring). The ML script was run in Claude's workspace: TF-IDF+LR macro-F1 0.512 on unseen merchants (baselines 0.067 / 0.261) and 0.993 on known merchants with new spellings. Re-run on the laptop: done 2026-12-11, identical results. Step 3.1 still needs the Kaggle dataset profile (download required).
Owner: K = Kafayat Ullah (AI/logic) · H = Hamza Rauf (app/API/DB) — per PROP §6(c)

## Session 1 — 30% committee demo (12 steps)
| # | Step | Deliverable the user can see/use | FR / ref | Owner | Status | Test log | Date |
|---|---|---|---|---|---|---|---|
| P | Planning | CLAUDE, PLAN, ONBOARDING, TRACK, SESSION_HANDOFF | — | K+H | [x] | — | 2026-12-08 |
| 0.1 | Environment | `flutter doctor` green, Supabase dev+test, `.env` values | ONBOARDING | K+H | [ ] | checklist | |
| U.1 | UI screens (sample data) | Welcome, Dashboard, Transactions, Simulator + Rescue, 5-tab nav (guide: docs/guides/STEP_U1_UI_SCREENS.md) | SRDS 3.4.1 | H | [~] | step_U1.md | |
| 0.2 | Connect 3 layers | App screen shows Backend + Database connected + DB time (guide: docs/guides/STEP_0.2_CONNECT.md) | SRDS 2.1, 5.1 | H | [~] | step_0.2.md | |
| 0.3 | Schema + app shell | all ERD tables on Supabase (Alembic), 6 categories seeded, Flutter 5-tab shell | SRDS 5.3, 3.4.1 | H | [~] | step_0.3.md | |
| 1.1 | Auth API | register / login / me + RBAC 403 in Swagger | FR-01, 02, 14; SR-01, 02 | H | [~] | step_1.1.md | |
| 1.2 | Profile API | income, salary date, reserve | FR-03, T3.2 | H | [~] | step_1.2.md | |
| 1.3 | Auth UI | login, register, profile, logout, admin user list | FR-01..03, 14 | H | [~] | step_1.3.md | |
| 2.1 | Wallet API | income, expense, balance, searchable history | FR-04..06, SR-03 | H | [~] | step_2.1.md | |
| 2.2 | Wallet UI | dashboard balance, add income/expense, history filters | FR-04..06 | H | [~] | step_2.2.md | |
| 2.3 | Delete transaction (soft delete): DELETE endpoint + app action; balance restored in one DB transaction; row kept, marked deleted (audit); deleting income refused if the balance would go below 0 (D8) | not in FR-04..06; user request 2026-12-11 | H | [x] approved, merged to main (local) | step_2.3.md | 2026-12-11 |
| 3.1 | Dataset prep | dataset profile report, cleaned + split data | PROP Pt 1, 4 | K | [~] | dataset_profile.md | |
| 3.2 | Baselines | majority / keyword / TF-IDF+LR metrics + model file | PROP Pt 4 | K | [~] laptop run 2026-12-11 reproduces the 12-09 metrics exactly (step_3.2_laptop_retrain.md); waiting: team verifies merchant_labels.csv + approval | categorization_baselines.md | 2026-12-11 |
| 3.3 | AI categorization live | auto-category on expense, confirm, override + log | FR-19, 09; PR-02 | K+H | [~] | step_3.3.md | |

## Session 2+ — remaining (21 steps)
| # | Step | FR | Owner | Status |
|---|---|---|---|---|
| 3.4 | DistilBERT fine-tune (Colab) vs baselines, swap if better | PROP Pt 3, FR-18 | K | [ ] |
| B.1 | Budgets + Bills API | FR-07, 08 | H | [ ] |
| B.2 | Budgets + Bills UI | FR-07, 08 | H | [ ] |
| 4.1 | Anomaly model + Z/IQR baselines + injected eval | FR-20 | K | [ ] |
| 4.2 | Anomaly integration + cold-start + UI badges | FR-20, PR-02 | K+H | [ ] |
| 5.1 | Spend series + forecast baselines | FR-21 | K | [ ] |
| 5.2 | LSTM training (Colab), time split | FR-21 | K | [ ] |
| 5.3 | Forecast integration + Analytics screen | FR-21, PR-04 | K+H | [ ] |
| 6.1 | Health Score engine + log + explanations + sensitivity | FR-22 | K | [x] approved, merged to main (local) | step_6.1.md | 2026-12-11 |
| 6.2 | HS gauge + details screen | FR-10 | H | [x] approved, merged to main (local); manual rows M-01..06 not yet reported | step_6.2.md | 2026-12-11 |
| 6.3 | Health Score = income vs expenses (D24, replaces the SRDS formula): engine, API, migration 0003, gauge/card/details | FR-10, FR-22 (amended) | K+H | [x] approved, merged to main (local) | step_6.3.md | 2026-12-11 |
| 7.1 | Safe-to-Spend + decision engine | FR-23, PR-03 | K | [ ] |
| 7.2 | Simulator UI cards | FR-11 | H | [ ] |
| 8.1 | Greedy rescue + exhaustive check + atomic accept/decline | FR-24, SR-05 | K | [ ] |
| 8.2 | Rescue plan action sheet | FR-12 | H | [ ] |
| 9.1 | Assistant intent parser + scoped SQL | FR-25 | K | [ ] |
| 9.2 | Assistant chat UI | FR-13 | H | [ ] |
| 10.1 | Admin user governance + audit log | FR-15 | H | [ ] |
| 10.2 | Admin category management | FR-16 | H | [ ] |
| 10.3 | Admin analytics + AI health + adapter switch | FR-17, 18 | H+K | [ ] |
| 11.1 | Full integration + performance tests. **Note (from 6.1):** Run RUN_LATENCY_TESTS=1 against Render for GET /health-score (and the categorizer latency test). Check that Render's region is close to Supabase's (Sydney); if not, that is the PR-01 fix, not query merging. | PR-01..05 | K+H | [ ] |
| 11.2 | HTTPS cloud deployment + final docs | SRDS 3.4.4, 4.3.4 | H | [~] partly: Render deploy (https://smartspend-jc57.onrender.com) + release APK v0.3.0 defaults to it; final docs pending |

Progress: 0 / 33 build steps (Planning done)
