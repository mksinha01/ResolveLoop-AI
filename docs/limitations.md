# Known Limitations

This document records the current technical limitations observed in the MVP implementation (`index.html`, `api/feedback.js`, `workflows/resolveloop_mvp.json`, and `database/schema.sql`).

1. **Star Rating Is Not Stored in PostgreSQL:**
   `index.html` collects a 1–5 star rating and `api/feedback.js` validates and forwards `rating` to n8n, but the `Validate` and `Create Ticket` nodes in `workflows/resolveloop_mvp.json` do not persist `rating` to the `tickets` table.
2. **Minute-Bucket Idempotency Edge Case:**
   `Validate` builds `idem_key` using `Math.floor(Date.now() / 60000)`. If a user double-clicks across a minute boundary (e.g., `:59` and `:01`), two separate tickets can be created. Using a client-generated `Idempotency-Key` UUID or sliding hash window in SQL would eliminate boundary misses.
3. **Regex-Based PII Redaction Is Best-Effort:**
   The redaction pass in `Validate` masks common patterns (`password/otp/cvv/pin`, emails/UPIs, Indian PAN format, and 9–19 digit numbers). Non-standard secrets or free-text personal details may slip through, and benign 9+ digit reference numbers may be over-redacted as `[NUMBER]`.
4. **No Bot Challenge (CAPTCHA) on Public Form:**
   While `api/feedback.js` validates input and `Create Ticket` caps submissions at 5 tickets per email per 10 minutes, a bot rotating email addresses can still submit requests unless Vercel WAF rate limiting and/or Cloudflare Turnstile is enabled.
5. **Static Staff Allowlist in Workflow Code:**
   `Parse Command` stores authorized Telegram `STAFF` user-to-group mappings inside a JS object in the n8n node. Scaling to more teams or rotating staff requires editing the workflow node rather than querying a `staff_members` table.
6. **Placeholder Fields in Exported Workflow Must Be Configured:**
   Before activating the exported `workflows/resolveloop_mvp.json`, `Alert Admin` (`REPLACE_GENERAL_CHAT_ID`), `Email Customer` / `Retry Email` (`fromEmail: "you@example.com"`), `Route`, `Parse Command`, and `Build Retry Message` require environment-specific IDs/addresses.
7. **Live Evaluation Metrics Pending Production Run:**
   The 30-sample classification benchmark (`tests/sample-feedback.json`) and live 12-case failure matrix are prepared in [`docs/test-results.md`](./test-results.md) and must be executed against the live deployment before claiming accuracy or latency figures.
