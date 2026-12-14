-- ResolveLoop AI PostgreSQL / Supabase Schema
-- Matches the queries used in workflows/resolveloop_mvp.json

CREATE TABLE IF NOT EXISTS tickets (
  ticket_id        TEXT PRIMARY KEY,
  email            TEXT NOT NULL,
  idem_key         TEXT NOT NULL UNIQUE,
  message          TEXT NOT NULL,
  safe_message     TEXT NOT NULL,
  masked_email     TEXT NOT NULL,
  category         TEXT CHECK (category IN ('billing', 'technical', 'general')),
  source           TEXT CHECK (source IN ('jev', 'groq', 'manual')),
  confidence       NUMERIC,
  classifier_note  TEXT,
  chat_id          TEXT,
  message_id       TEXT,
  status           TEXT NOT NULL DEFAULT 'NEW' CHECK (
                     status IN (
                       'NEW',
                       'ASSIGNMENT_PENDING',
                       'ASSIGNED',
                       'ASSIGNMENT_FAILED',
                       'RESOLVED_PENDING_EMAIL',
                       'RESOLVED_EMAIL_PENDING',
                       'RESOLVED',
                       'EMAIL_FAILED'
                     )
                   ),
  resolved_by      TEXT,
  note             TEXT,
  attempts         INTEGER NOT NULL DEFAULT 0,
  notified_at      TIMESTAMPTZ,
  created_at       TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at       TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- Supports the 10-minute per-email rate limit check in Create Ticket
CREATE INDEX IF NOT EXISTS idx_tickets_email_created_at
  ON tickets (email, created_at DESC);

-- Supports atomic /resolve lookup by Telegram chat_id + reply message_id
CREATE INDEX IF NOT EXISTS idx_tickets_chat_message
  ON tickets (chat_id, message_id)
  WHERE chat_id IS NOT NULL AND message_id IS NOT NULL;

-- Supports the 5-minute retry sweep (FOR UPDATE SKIP LOCKED)
CREATE INDEX IF NOT EXISTS idx_tickets_retry_status_updated
  ON tickets (status, updated_at)
  WHERE attempts < 5;
