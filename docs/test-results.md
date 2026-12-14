# Test Results & Verification Log

> **Integrity Note:** Only tests actually executed in this repository are marked as passed below. Live end-to-end production tests and the 30-message AI accuracy benchmark are prepared for execution against the live Vercel + n8n + Supabase + Telegram deployment and remain marked **Pending live run** until measured.

---

## 1. Local Automated Verification (Executed)

| Check | Scope | Result | Notes |
| :--- | :--- | :--- | :--- |
| Serverless JS syntax (`node --check api/feedback.js`) | `api/feedback.js` | **Passed** | Valid ESM syntax on Node v22.16.0 |
| Config JSON validation (`package.json`, `vercel.json`) | Root configs | **Passed** | Valid JSON |
| Unit tests on `POST` handler (`api/feedback.js`) | Input validation, env checks, mocked `fetch` | **Passed** | Verified `400` on invalid JSON/email/rating, `500` on missing env vars, `200` with `X-API-Key`, `redirect: "error"`, and `Cache-Control: no-store` |
| Dataset & workflow JSON validation | `tests/sample-feedback.json`, `workflows/resolveloop_mvp.json` | **Passed** | Verified 30 labeled items (10 billing, 10 technical, 10 general) and valid n8n JSON with sanitized placeholders |

---

## 2. Final Production Testing Checklist (0 / 12 Live Runs Recorded)

Execute each case against the live Vercel + n8n production environment and record the observed ticket ID / HTTP status.

| # | Scenario | Expected Behavior | Status | Observed Evidence |
| :-: | :--- | :--- | :--- | :--- |
| 1 | Billing classification | Feedback reaches Billing Telegram group | Pending live run | — |
| 2 | Technical classification | Feedback reaches Technical Telegram group | Pending live run | — |
| 3 | General classification | Feedback reaches General Telegram group | Pending live run | — |
| 4 | Jev API failure | Groq fallback (`openai/gpt-oss-20b`) activates | Pending live run | — |
| 5 | Both AI models fail | General group receives `⚠️ MANUAL REVIEW REQUIRED` ticket | Pending live run | — |
| 6 | Duplicate feedback | Same `ticket_id` returned within 1-minute bucket (`duplicate: true`) | Pending live run | — |
| 7 | Invalid email | Rejected with HTTP `400` (`api/feedback.js` & `Validate`) | Pending live run *(mocked unit check passed)* | — |
| 8 | Unauthorized staff | Non-allowlisted `/resolve` rejected by `Parse Command` -> `Reply Rejected` | Pending live run | — |
| 9 | Duplicate resolution | Second `/resolve` rejected by `Claim Ticket` -> `Reply Not Open`; no duplicate email | Pending live run | — |
| 10 | Email failure | Status saved as `RESOLVED_EMAIL_PENDING`; 5-min retry loop resends | Pending live run | — |
| 11 | Telegram failure | Status stays `ASSIGNMENT_PENDING`; 5-min retry loop delivers & saves `message_id` | Pending live run | — |
| 12 | Webhook security | Direct `POST` to n8n without `X-API-Key` is rejected (`401`/`403`) | Pending live run | — |

---

## 3. AI Classification Benchmark (30 Labeled Messages)

Dataset: [`tests/sample-feedback.json`](../tests/sample-feedback.json) (`10` billing, `10` technical, `10` general).

Formula:
$$\text{Accuracy} = \frac{\text{Correct predictions}}{\text{Total predictions}} \times 100$$

| Metric | Measured Result |
| :--- | :--- |
| Total test messages | `30` |
| Correct classifications | `To measure` |
| Classification accuracy | `To measure` |
| Average processing time | `To measure` |
| Groq fallback rate | `To measure` |
| Successful resolution rate | `To measure` |
| Average API cost per ticket | `To measure` (observed `Jev 1.14` / TypeSafe calls in OpenRouter: `$0.0000184` and `$0.0000186`, avg `~$0.0000185` / classification) |
