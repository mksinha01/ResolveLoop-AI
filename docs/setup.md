# Setup & Deployment Guide

Follow these steps to reproduce **ResolveLoop AI** from scratch.

## Prerequisites

- **Vercel** account (Hobby or Pro; `vercel.json` requests `maxDuration: 60` for `api/feedback.js`)
- **n8n Cloud** (or self-hosted n8n instance)
- **Supabase** (PostgreSQL database)
- **OpenRouter API Key** (for `jev-latest` on `/api/v1/systemone`)
- **Groq API Key** (for `openai/gpt-oss-20b` fallback)
- **Telegram Bot** (`@BotFather`) + 3 department groups (Billing, Technical, General)
- **SMTP credentials** (e.g., Gmail App Password)

## 1. Initialize PostgreSQL / Supabase Schema

Run [`database/schema.sql`](../database/schema.sql) in the Supabase SQL Editor to create the `tickets` table and supporting indexes.

## 2. Configure Telegram Groups & Staff IDs

1. Create a Telegram bot via `@BotFather` and capture the Bot Token.
2. Create three Telegram groups (`Billing`, `Technical`, `General`) and add the bot to each group (disable privacy mode or make the bot an admin so it can read `/resolve` replies).
3. Obtain the three group chat IDs (negative integers like `-100...` or `-5...`) and the Telegram user IDs of authorized support staff.

## 3. Import & Configure the n8n Workflow

1. In n8n, import [`workflows/resolveloop_mvp.json`](../workflows/resolveloop_mvp.json).
2. Configure credentials in n8n:
   - **Header Auth (`N8N_API_KEY`):** Name = `X-API-Key`, Value = your generated 32-byte hex secret:
     ```bash
     node -e "console.log(require('crypto').randomBytes(32).toString('hex'))"
     ```
   - **Postgres account:** Supabase connection host, database, user, password, SSL enabled.
   - **OpenRouter (`openrouter`):** Bearer Auth with your OpenRouter API key.
   - **Groq (`Bearer Auth account`):** Bearer Auth with your Groq API key.
   - **Telegram (`ResolveLoopAI`):** Bot Token from `@BotFather`.
   - **SMTP (`SMTP account`):** Your outbound mail server credentials.
3. Replace the placeholder IDs inside the imported workflow nodes:
   - **`Route`** node: Replace `REPLACE_BILLING_CHAT_ID`, `REPLACE_TECHNICAL_CHAT_ID`, and `REPLACE_GENERAL_CHAT_ID` in `CHATS`.
   - **`Parse Command`** node: Replace `REPLACE_STAFF_TELEGRAM_USER_ID` and the group IDs in `STAFF`.
   - **`Build Retry Message`** node: Replace `REPLACE_GENERAL_CHAT_ID`.
   - **`Alert Admin`** node: Set `Chat ID` from `REPLACE_GENERAL_CHAT_ID` to your General/Admin Telegram group ID.
   - **`Email Customer`** and **`Retry Email`** nodes: Replace `you@example.com` in `From Email` with your verified SMTP sender address.
4. Ensure **Feedback Webhook** has `Authentication = Header Auth`, `Response Mode = Using 'Respond to Webhook' Node`, and **no** temporary `*` Allowed Origins override.
5. Save and **Publish / Activate** the workflow, and copy the **Production Webhook URL** (e.g., `https://<your-n8n-host>/webhook/feedback`).

## 4. Configure Vercel Environment & Deploy

1. Copy `.env.example` to `.env` for local reference (never commit `.env`).
2. In **Vercel Dashboard → Project → Settings → Environment Variables**, configure:
   - `N8N_WEBHOOK_URL` = your n8n production webhook URL
   - `N8N_API_KEY` = the exact `X-API-Key` secret configured in n8n
3. Deploy using Framework Preset **Other** (`vercel --prod` or via GitHub integration).

## 5. Recommended Production Hardening (Vercel WAF)

Configure a Vercel Firewall rate-limiting rule for public abuse protection:
- **Path:** `/api/feedback`
- **Method:** `POST`
- **Limit:** `5` requests per `60` seconds per IP address
