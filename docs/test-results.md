# Test Results & Verification Log

> **Integrity Note:** Every result below reflects directly observed local checks and live HTTP executions against `https://manojk88.app.n8n.cloud/webhook/feedback` on `2026-12-14`. Unexecuted Telegram `/resolve`, SMTP retry, and fault-injection scenarios remain marked **Pending manual test** until executed and verified.

---

## 1. Local Automated Verification (Executed)

| Check | Scope | Result | Notes |
| :--- | :--- | :--- | :--- |
| Serverless JS syntax (`node --check api/feedback.js`) | `api/feedback.js` | **Passed** | Valid ESM syntax on Node v22.16.0 |
| Config JSON validation (`package.json`, `vercel.json`) | Root configs | **Passed** | Valid JSON |
| Unit tests on `POST` handler (`api/feedback.js`) | Input validation, env checks, mocked `fetch` | **Passed** | Verified `400` on invalid JSON/email/rating, `500` on missing env vars, `200` with `X-API-Key`, `redirect: "error"`, and `Cache-Control: no-store` |
| Dataset & workflow JSON validation | `tests/sample-feedback.json`, `workflows/resolveloop_mvp.json` | **Passed** | Verified 30 labeled items (10 billing, 10 technical, 10 general) and valid n8n JSON with sanitized placeholders |

---

## 2. Final Production Testing Checklist (7 Passed / 5 Skipped Manual & Fault-Injection Tests)

| # | Scenario | Expected Behavior | Status | Observed Evidence |
| :-: | :--- | :--- | :--- | :--- |
| 1 | Billing classification | Feedback reaches Billing Telegram group | **Passed (Live)** | 10/10 Billing samples (`B01`–`B10`) classified `billing` and returned `status: "ASSIGNED"` |
| 2 | Technical classification | Feedback reaches Technical Telegram group | **Passed (Live)** | 10/10 Technical samples (`T01`–`T10`) classified `technical` and returned `status: "ASSIGNED"` |
| 3 | General classification | Feedback reaches General Telegram group | **Passed (Live)** | 10/10 General samples (`G01`–`G10`) classified `general` and returned `status: "ASSIGNED"` |
| 4 | Jev API failure | Groq fallback (`openai/gpt-oss-20b`) activates | **Skipped fault-injection** *(Natural fallback observed)* | Natural Groq fallback observed on `G10` (`source: "groq"`, `2248 ms`); forced Jev outage skipped |
| 5 | Both AI models fail | General group receives `⚠️ MANUAL REVIEW REQUIRED` ticket | **Skipped fault-injection** *(Manual-review path observed)* | Manual-review fallback path (`source: "manual"`, `manual_review: true`, `category: "general"`) observed on short ambiguous probe `T-MXNJP45Y71`; forced dual-outage skipped |
| 6 | Duplicate feedback | Same `ticket_id` returned within 1-minute bucket (`duplicate: true`) | **Passed (Live)** | First POST returned `201` (`T-MXNJP7LIQJ`, `1658 ms`); immediate duplicate returned `200` (`{"ticket_id":"T-MXNJP7LIQJ","duplicate":true}`, `676 ms`) |
| 7 | Invalid email | Rejected with HTTP `400` (`api/feedback.js` & `Validate`) | **Passed (Live + Unit)** | Live POST with `not-an-email` returned `400` (`{"error":"Valid email and message (max 2000 chars) required"}`, `1326 ms`) |
| 8 | Unauthorized staff | Non-allowlisted `/resolve` rejected by `Parse Command` -> `Reply Rejected` | **Skipped (Manual)** | Configured in `Parse Command` (`STAFF` allowlist); live second-account test skipped |
| 9 | Duplicate resolution | Second `/resolve` rejected by `Claim Ticket` -> `Reply Not Open`; no duplicate email | **Passed (Live)** | `T-MXNJP45Y71` resolved once (`✅ T-MXNJP45Y71 resolved, customer emailed.`); second `/resolve` rejected with `This ticket is not open: already resolved or being resolved.` (see [`telegram_resolve.jpg`](../assets/telegram_resolve.jpg)) |
| 10 | Email failure | Status saved as `RESOLVED_EMAIL_PENDING`; 5-min retry loop resends | **Skipped (Fault-injection)** | Retry SQL (`FOR UPDATE SKIP LOCKED`) and `Retry Email` configured; live SMTP fault test skipped |
| 11 | Telegram failure | Status stays `ASSIGNMENT_PENDING`; 5-min retry loop delivers & saves `message_id` | **Skipped (Fault-injection)** | `Persist Routing` + `Retry Telegram` configured; live Telegram fault test skipped |
| 12 | Webhook security | Direct `POST` to n8n without `X-API-Key` is rejected (`401`/`403`) | **Passed (Live)** | Live `POST` with no `X-API-Key` and wrong key both rejected with `403 Authorization data is wrong!` |

---

## 3. AI Classification Benchmark (30 Labeled Messages — Executed Live)

Dataset: [`tests/sample-feedback.json`](../tests/sample-feedback.json) (`10` billing, `10` technical, `10` general).

Formula:
$$\text{Accuracy} = \frac{\text{Correct predictions}}{\text{Total predictions}} \times 100 = \frac{30}{30} \times 100 = 100.00\%$$

| Metric | Measured Result |
| :--- | :--- |
| Total test messages | `30` |
| Correct classifications | `30` |
| Classification accuracy | `100.00%` |
| Average end-to-end processing time | `2,042 ms` (`2.04 s`) *(includes Postgres, AI, and Telegram assignment)* |
| Groq fallback rate | `3.33%` (`1 / 30` — `G10`; `29 / 30` handled by `Jev`) |
| Telegram assignment rate | `100.00%` (`30 / 30` returned `status: "ASSIGNED"`) |
| Successful resolution rate | `100.00%` on tested `/resolve` tickets (`T-MXNJP45Y71`, `T-MXNJQTNT31` confirmed in Telegram + `T-MXNG3ERQLO` verified in Gmail; see [`telegram_resolve.jpg`](../assets/telegram_resolve.jpg), [`customer_email.jpg`](../assets/customer_email.jpg)) |
| Average Jev API cost per ticket | `$0.00001906` (`$0.0005718` total across all 30 tickets; `453.8` avg input tok, `58` output tok, `148 ms` avg TTFT on `typesafe/jev-1.14-20261014`; plus 1 Groq fallback call on `G10`) |

### Per-Sample Live Results

| ID | Expected | Predicted | Match | Source | Status | Ticket ID | Latency (ms) |
| :--- | :--- | :--- | :---: | :--- | :--- | :--- | :---: |
| B01 | billing | billing | Yes | jev | ASSIGNED | `T-MXNJPSR4BH` | 4698 |
| B02 | billing | billing | Yes | jev | ASSIGNED | `T-MXNJPUY8OD` | 1608 |
| B03 | billing | billing | Yes | jev | ASSIGNED | `T-MXNJPWUKAR` | 2281 |
| B04 | billing | billing | Yes | jev | ASSIGNED | `T-MXNJPYKIXF` | 1836 |
| B05 | billing | billing | Yes | jev | ASSIGNED | `T-MXNJQ03HCA` | 1564 |
| B06 | billing | billing | Yes | jev | ASSIGNED | `T-MXNJQ1JHKG` | 1798 |
| B07 | billing | billing | Yes | jev | ASSIGNED | `T-MXNJQ35FUK` | 1764 |
| B08 | billing | billing | Yes | jev | ASSIGNED | `T-MXNJQ4QZ40` | 1867 |
| B09 | billing | billing | Yes | jev | ASSIGNED | `T-MXNJQ6F1ZY` | 1583 |
| B10 | billing | billing | Yes | jev | ASSIGNED | `T-MXNJQ7VP5Q` | 1671 |
| T01 | technical | technical | Yes | jev | ASSIGNED | `T-MXNJQ9EHYV` | 1645 |
| T02 | technical | technical | Yes | jev | ASSIGNED | `T-MXNJQAWU7P` | 4763 |
| T03 | technical | technical | Yes | jev | ASSIGNED | `T-MXNJQEU8S` | 1567 |
| T04 | technical | technical | Yes | jev | ASSIGNED | `T-MXNJQGAQGD` | 1826 |
| T05 | technical | technical | Yes | jev | ASSIGNED | `T-MXNJQHZF2S` | 1739 |
| T06 | technical | technical | Yes | jev | ASSIGNED | `T-MXNJQJIUZW` | 1846 |
| T07 | technical | technical | Yes | jev | ASSIGNED | `T-MXNJQL68E7` | 1637 |
| T08 | technical | technical | Yes | jev | ASSIGNED | `T-MXNJQMOZE1` | 1614 |
| T09 | technical | technical | Yes | jev | ASSIGNED | `T-MXNJQO64P6` | 1668 |
| T10 | technical | technical | Yes | jev | ASSIGNED | `T-MXNJQPP2JV` | 4816 |
| G01 | general | general | Yes | jev | ASSIGNED | `T-MXNJQTNT31` | 1734 |
| G02 | general | general | Yes | jev | ASSIGNED | `T-MXNJQV8JBF` | 1732 |
| G03 | general | general | Yes | jev | ASSIGNED | `T-MXNJQWS0UM` | 1848 |
| G04 | general | general | Yes | jev | ASSIGNED | `T-MXNJQYGM9N` | 1630 |
| G05 | general | general | Yes | jev | ASSIGNED | `T-MXNJQZZRPO` | 1633 |
| G06 | general | general | Yes | jev | ASSIGNED | `T-MXNJR1GR4Q` | 1635 |
| G07 | general | general | Yes | jev | ASSIGNED | `T-MXNJR2YHUV` | 1739 |
| G08 | general | general | Yes | jev | ASSIGNED | `T-MXNJR4JA4B` | 1644 |
| G09 | general | general | Yes | jev | ASSIGNED | `T-MXNJR61LME` | 1637 |
| G10 | general | general | Yes | groq | ASSIGNED | `T-MXNJR7KDFP` | 2248 |
