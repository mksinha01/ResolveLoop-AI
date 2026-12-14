# System Architecture

ResolveLoop AI implements a closed-loop feedback pipeline that accepts customer feedback on Vercel, validates and routes it with dual AI fallback inside n8n Cloud, persists state transitions in Supabase PostgreSQL, notifies department teams in Telegram, and closes the loop via human-verified `/resolve` commands and SMTP email delivery.

## End-to-End Flow

```mermaid
flowchart TD
    A[Customer Browser<br/>index.html] -->|POST /api/feedback| B[Vercel Serverless API<br/>api/feedback.js]
    B -->|Validate email, rating 1-5, msg <= 1000<br/>Add X-API-Key header| C[n8n Webhook<br/>POST /feedback]
    C --> D[Validate & PII Masking<br/>safe_message + masked_email + idem_key]
    D -->|Invalid| R400[400 Bad Request]
    D -->|Valid| E[(Supabase Postgres<br/>Create Ticket)]
    E -->|Duplicate idem_key| R200[200 Duplicate Ticket ID]
    E -->|>= 5 tickets in 10 min| R429[429 Rate Limited]
    E -->|New Ticket| F[Jev Classify<br/>openrouter.ai/api/v1/systemone]
    F --> G{Valid & p >= 0.75<br/>& noul < 0.5?}
    G -->|Yes| I[Route & Persist Routing<br/>status = ASSIGNMENT_PENDING]
    G -->|No / Error| H[Groq Fallback<br/>openai/gpt-oss-20b JSON schema]
    H -->|Valid & conf >= 0.6 & !manual_review| I
    H -->|Uncertain / Error| I2[Route to General<br/>manual_review = true]
    I --> J[Send to Department Telegram Group<br/>Billing / Technical / General]
    I2 --> J
    J --> K[(Save Assignment<br/>status = ASSIGNED + message_id)]
    K --> L[201 Created]

    M[Staff Reply in Telegram<br/>/resolve note] --> N[Parse & Authorize<br/>STAFF allowlist + reply_to_message]
    N -->|Unauthorized / Invalid| N_ERR[Reply Rejected]
    N -->|Authorized| O[(Claim Ticket Atomically<br/>status: ASSIGNED -> RESOLVED_PENDING_EMAIL)]
    O -->|Already claimed / not ticket| O_ERR[Reply Not Open]
    O -->|Claimed| P[SMTP Email Customer]
    P --> Q[(Save Email Status<br/>RESOLVED or RESOLVED_EMAIL_PENDING)]
    Q --> S[Confirm in Telegram Group]

    T[Schedule Trigger<br/>Every 5 Min] --> U[(Claim Retry Jobs<br/>attempts < 5, FOR UPDATE SKIP LOCKED)]
    U -->|RESOLVED*| V[Retry Email -> Save Email Retry]
    U -->|NEW / ASSIGNMENT_PENDING| W[Retry Telegram -> Save Telegram Retry]
    V --> X{status ends with FAILED?}
    W --> X
    X -->|Yes, attempts >= 5| Y[Alert Admin in Telegram]
```

## Ticket State Machine

| Status | Meaning | Next Transition |
| :--- | :--- | :--- |
| `NEW` | Inserted by `Create Ticket` | `ASSIGNMENT_PENDING` (after routing) or retried after 10 min |
| `ASSIGNMENT_PENDING` | Routing persisted; waiting for Telegram delivery | `ASSIGNED` (with `message_id`) or retried after 4 min |
| `ASSIGNED` | Posted in department Telegram group | `RESOLVED_PENDING_EMAIL` (claimed atomically via `/resolve`) |
| `ASSIGNMENT_FAILED` | Telegram delivery failed after 5 retry attempts | Admin alerted (`Alert Admin`) |
| `RESOLVED_PENDING_EMAIL` | Claimed by authorized staff; SMTP send in progress | `RESOLVED` or `RESOLVED_EMAIL_PENDING` (or retried after 10 min) |
| `RESOLVED_EMAIL_PENDING` | Initial SMTP delivery failed; queued for retry | `RESOLVED` or `EMAIL_FAILED` after 5 retry attempts |
| `RESOLVED` | Customer notified via SMTP (`notified_at` recorded) | Terminal |
| `EMAIL_FAILED` | Email delivery failed after 5 retry attempts | Terminal; admin alerted |

## Key Engineering Decisions

1. **Same-Origin Serverless Proxy (`api/feedback.js`):** Keeps `N8N_API_KEY` and `N8N_WEBHOOK_URL` off the browser and eliminates cross-origin CORS exposure on the n8n webhook.
2. **Structured Primary Classification + Fallback (`Jev` -> `Groq` -> `Manual Review`):**
   - Primary (`Jev` via OpenRouter `systemone` endpoint, `jev-latest`) provides calibrated choice probabilities and a `needs_human_review` (`noul`) signal, accepted only when `p >= 0.75` and `review < 0.5`.
   - Fallback (`Groq` `openai/gpt-oss-20b` with strict JSON schema and `temperature: 0`) handles Jev outages or low-confidence cases (`confidence >= 0.6` and `!manual_review`).
   - Fail-safe routing sends unresolved/uncertain items to the `General` Telegram group tagged `⚠️ MANUAL REVIEW REQUIRED`.
3. **Atomic PostgreSQL Claims:**
   - Ticket creation uses `ON CONFLICT (idem_key)` plus a 10-minute per-email count window (`n < 5`) in a single CTE statement.
   - Staff resolution updates `WHERE chat_id=$1 AND message_id=$2 AND status='ASSIGNED'`, guaranteeing only one `/resolve` command can claim and email a customer.
   - The 5-minute retry worker uses `FOR UPDATE SKIP LOCKED` to avoid duplicate retry runs.
4. **PII Redaction Before External AI/Chat Calls:** `Validate` preserves the raw `message` and `email` in Postgres (needed for customer resolution email), while only `safe_message` and `masked_email` are sent to Jev, Groq, and Telegram.
