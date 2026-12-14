# ResolveLoop AI

Closed-loop customer feedback routing, AI triage, human-verified resolution, and customer notification system built with **Vercel**, **n8n Cloud**, **Jev (OpenRouter)**, **Groq**, **Supabase PostgreSQL**, **Telegram**, and **SMTP**.



[![Watch ResolveLoop AI Demo Video](./brag-output/brag.jpg)](./brag-output/brag.mp4)

> **[▶ Watch Demo Video (`brag-output/brag.mp4`)](./brag-output/brag.mp4)**

![ResolveLoop AI Architecture](./assets/architecture.jpg)

---

## 1. Project Overview

**ResolveLoop AI** automates the lifecycle of customer feedback from submission to verified closure:
1. A customer submits a rating, feedback message, and email address through a single-page web UI hosted on Vercel.
2. A same-origin Vercel Serverless Function (`api/feedback.js`) validates inputs and forwards the request securely to n8n Cloud using a server-side `X-API-Key`.
3. n8n masks PII, enforces idempotency and per-email rate limits in Supabase PostgreSQL, classifies the feedback (`billing`, `technical`, or `general`) using **Jev** with **Groq** fallback, and routes the ticket to the right Telegram department group.
4. Authorized staff reply to the ticket message in Telegram using `/resolve <resolution note>`.
5. PostgreSQL atomically claims the ticket, emails the resolution note to the customer via SMTP, and confirms closure in Telegram—while a 5-minute background retry loop recovers transient Telegram or SMTP failures.

---

## 2. Problem Statement

Growing product teams struggle with customer feedback across disconnected forms and inboxes:
- Manual triage delays routing of urgent billing or outage reports.
- Raw customer submissions often contain sensitive PII (emails, phone numbers, OTPs, passwords) that shouldn't be broadcast to third-party LLMs or team chat channels.
- Automation workflows frequently lack idempotency, fallback models, concurrent-resolution locking, or retry queues when downstream APIs fail.
- Customers rarely receive confirmation once their issue is resolved, leaving the feedback loop open.

---

## 3. Proposed Solution

ResolveLoop AI closes the feedback loop end-to-end with production safeguards:
- **Zero exposed secrets:** Browser requests hit `/api/feedback` on the same origin; `N8N_API_KEY` and `N8N_WEBHOOK_URL` stay exclusively on the server.
- **Confidence-gated dual AI routing:** Jev (`jev-latest` via OpenRouter `systemone`) provides structured classification + human-review scoring (`noul`). Low-confidence or failed calls fail over to Groq (`openai/gpt-oss-20b` strict JSON schema), and double-failures safely route to `General` flagged `⚠️ MANUAL REVIEW REQUIRED`.
- **Atomic PostgreSQL state transitions:** `ON CONFLICT (idem_key)` deduplicates bursts, `WHERE status='ASSIGNED'` prevents duplicate `/resolve` emails, and `FOR UPDATE SKIP LOCKED` powers a 5-minute retry worker.

---

## 4. Live Demo

- **Live Vercel URL:** [https://resolveai-ashy.vercel.app/](https://resolveai-ashy.vercel.app/)
- **Demo Video:** [Watch `brag-output/brag.mp4`](./brag-output/brag.mp4)
- **Repository:** [mksinha01/ResolveLoop-AI](https://github.com/mksinha01/ResolveLoop-AI)

---

## 5. System Architecture

```mermaid
flowchart LR
    UI[index.html<br/>Vercel Static UI] -->|POST /api/feedback| API[api/feedback.js<br/>Vercel Serverless Proxy]
    API -->|HTTPS + X-API-Key| N8N[n8n Feedback Webhook]
    N8N --> VAL[Validate & PII Redact]
    VAL --> DB[(Supabase Postgres<br/>tickets)]
    DB --> JEV[Jev via OpenRouter<br/>p >= 0.75, noul < 0.5]
    JEV -->|Uncertain / Error| GROQ[Groq Fallback<br/>gpt-oss-20b JSON Schema]
    JEV -->|Confident| TG[Telegram Group<br/>Billing / Technical / General]
    GROQ --> TG
    TG -->|Authorized /resolve| CLAIM[Atomic Postgres Claim]
    CLAIM --> SMTP[SMTP Customer Email]
    DB -.->|Every 5 min<br/>attempts < 5| RETRY[Retry Worker & Admin Alert]
```

See [`docs/architecture.md`](./docs/architecture.md) for the full state machine and workflow diagram.

---

## 6. Technology Stack

| Layer | Technology | Role |
| :--- | :--- | :--- |
| Frontend | HTML, CSS, Vanilla JavaScript ([`index.html`](./index.html)) | Zero-build glassmorphic feedback form |
| Serverless Proxy | Node.js ESM on Vercel ([`api/feedback.js`](./api/feedback.js)) | Input validation, timeout handling, secret injection |
| Orchestration | n8n Cloud ([`workflows/resolveloop_mvp.json`](./workflows/resolveloop_mvp.json)) | Webhook, routing, Telegram bot commands, 5-min retry loop |
| Primary AI | Jev (`jev-latest`) via OpenRouter `/api/v1/systemone` | Calibrated `choice` + `needs_human_review` (`noul`) |
| Fallback AI | Groq (`openai/gpt-oss-20b`) | Strict JSON-schema classification fallback |
| Database | Supabase PostgreSQL ([`database/schema.sql`](./database/schema.sql)) | Ticket persistence, deduplication, atomic locks, retry queue |
| Team Ops | Telegram Bot API | Department routing and `/resolve` human verification |
| Notification | SMTP (Gmail / transactional mail) | Customer resolution emails |

---

## 7. Repository Structure

```text
ResolveLoop-AI/
├── index.html
├── api/
│   └── feedback.js
├── workflows/
│   └── resolveloop_mvp.json
├── database/
│   └── schema.sql
├── docs/
│   ├── architecture.md
│   ├── setup.md
│   ├── limitations.md
│   └── test-results.md
├── tests/
│   └── sample-feedback.json
├── assets/
│   └── README.md
├── package.json
├── vercel.json
├── .env.example
├── .gitignore
├── README.md
└── LICENSE
```

---

## 8. Setup Instructions

1. Run [`database/schema.sql`](./database/schema.sql) in Supabase SQL Editor.
2. Import [`workflows/resolveloop_mvp.json`](./workflows/resolveloop_mvp.json) into n8n, attach credentials, and replace the placeholder Telegram group IDs, staff IDs, and `fromEmail`.
3. Configure `N8N_WEBHOOK_URL` and `N8N_API_KEY` in Vercel Project Environment Variables (see [`.env.example`](./.env.example)).
4. Deploy to Vercel (`Framework Preset: Other`) and optionally enable Vercel WAF rate limiting on `POST /api/feedback`.

Full step-by-step instructions are in [`docs/setup.md`](./docs/setup.md).

---

## 9. Engineering Decisions

- **Why Jev + Groq instead of a single LLM:** OpenRouter's `systemone` endpoint with `jev-latest` (`typesafe/jev-1.14-20261014` via TypeSafe) returns explicit per-choice probabilities and a dedicated `needs_human_review` (`noul`) score (`p >= 0.75 && review < 0.5`) at a measured `$0.00001906` average per ticket across 30 benchmark calls (`$0.0005718` total, `148 ms` avg TTFT, ~`$0.19` per 10,000 Jev calls). When Jev is uncertain or unavailable, Groq's `openai/gpt-oss-20b` with `temperature: 0` and strict JSON schema acts as a fast fallback (`confidence >= 0.6 && !manual_review`), and double-failure safely falls back to manual review in `General`.
- **Why PostgreSQL for concurrency:** A single CTE handles rate-limit counting (`< 5` per email per 10 min) and idempotent inserts (`ON CONFLICT (idem_key)`), while `/resolve` uses an atomic conditional `UPDATE ... WHERE status='ASSIGNED'` so two staff replies cannot double-email a customer.
- **Why Telegram for staff resolution:** Lightweight group routing + native reply threading (`reply_to_message`) lets staff resolve tickets in one message (`/resolve <note>`) verified against an explicit `STAFF` user-to-chat allowlist.

---

## 10. Security

- **Server-side secret isolation:** `N8N_API_KEY` is injected only inside `api/feedback.js` and never shipped to `index.html`.
- **Webhook authentication:** n8n `Feedback Webhook` enforces `Header Auth` (`X-API-Key`) with no wildcard CORS override.
- **PII redaction:** Before sending text to Jev, Groq, or Telegram, n8n `Validate` masks passwords/OTPs/CVVs/PINs, emails/UPIs, PAN numbers, and 9–19 digit numbers (`safe_message`), and masks customer emails (`masked_email`).
- **Prompt-injection framing:** Both Jev instructions and Groq system prompt explicitly mark customer text as untrusted data.

---

## 11. Testing Results

- **30-sample live classification benchmark:** `30 / 30` (`100.00%` accuracy) across 10 billing, 10 technical, and 10 general messages in [`tests/sample-feedback.json`](./tests/sample-feedback.json), `100.00%` (`30 / 30`) Telegram `ASSIGNED` delivery, `2,042 ms` average end-to-end latency, and `3.33%` (`1 / 30`) natural Groq fallback rate (`29` Jev, `1` Groq).
- **Live validation & deduplication:** Invalid email returned HTTP `400`; duplicate submission within 1 minute returned HTTP `200` with `duplicate: true` and the original `ticket_id`.
- **Full checklist & open verification items:** See [`docs/test-results.md`](./docs/test-results.md) (including republishing n8n Header Auth verification and Telegram `/resolve` + fault-injection checks).

---

## 12. Known Limitations & Future Improvements

See [`docs/limitations.md`](./docs/limitations.md) for current technical gaps (including unpersisted `rating` in n8n, minute-bucket idempotency edge cases, regex-based PII masking, and static `STAFF` map).

**With more time:**
- Persist `rating` in `tickets` and build a resolution analytics & CSAT dashboard.
- Replace minute-bucket `idem_key` with a client-generated `Idempotency-Key` UUID.
- Move authorized Telegram `STAFF` mappings into a PostgreSQL table managed via admin commands.
- Add Cloudflare Turnstile CAPTCHA, SLA escalation alerts, and automated CI evaluation against `tests/sample-feedback.json`.

---

## License

MIT — see [`LICENSE`](./LICENSE).
