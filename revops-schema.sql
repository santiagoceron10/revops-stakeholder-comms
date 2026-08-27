-- RevOps · Stakeholder Update Composer — schema + seed (Postgres 16)
-- Idempotent: safe to re-run to reset the demo between takes.
-- DB: revops | user: n8n | reached by n8n at host "n8n-postgres" port 5432 (shared docker network).
-- No secrets in this file. Create the Postgres credential in the n8n UI.
--
-- This agent reuses the `opportunities` table from the reference agent
-- (revops-deal-review), extended with an `activity_notes` column so there's
-- a short recent-activity summary for the LLM to draw from. It adds two new
-- tables: `stakeholders` (the people on the deal) and `stakeholder_updates`
-- (the per-person drafts this agent produces).
--
-- Dates are computed relative to CURRENT_DATE so the seed tells the same
-- story every time you reset it.

BEGIN;

DROP TABLE IF EXISTS stakeholder_updates CASCADE;
DROP TABLE IF EXISTS stakeholders CASCADE;
DROP TABLE IF EXISTS opportunities CASCADE;

CREATE TABLE opportunities (
  id                  serial PRIMARY KEY,
  name                text    NOT NULL,               -- e.g. "Acme — Platform Expansion"
  account             text    NOT NULL,
  owner_rep           text    NOT NULL,
  stage               text    NOT NULL,               -- Discovery / Demo / Proposal / Negotiation / ClosedWon / ClosedLost
  amount              numeric NOT NULL DEFAULT 0,
  created_date        date    NOT NULL,
  close_date          date    NOT NULL,               -- expected close
  last_activity_date  date,                            -- most recent touch
  days_in_stage       int     NOT NULL DEFAULT 0,     -- days in current stage
  champion_identified boolean NOT NULL DEFAULT false,
  competitor          text,                            -- nullable
  next_step           text,                            -- nullable
  pushed_count        int     NOT NULL DEFAULT 0,     -- # times close_date has slipped
  -- SWAP-POINT: ACTIVITY-SOURCE — a short seed summary standing in for real
  -- CRM activity / email-thread history, which is what would feed this field
  -- in production.
  activity_notes      text
);

CREATE TABLE stakeholders (
  id             serial PRIMARY KEY,
  opportunity_id int  NOT NULL REFERENCES opportunities(id),
  name           text NOT NULL,
  role           text NOT NULL CHECK (role IN ('economic_buyer','champion','technical','procurement','user')),
  email          text NOT NULL,
  sentiment      text NOT NULL DEFAULT 'neutral' CHECK (sentiment IN ('positive','neutral','at_risk'))
);

CREATE TABLE stakeholder_updates (
  id             serial PRIMARY KEY,
  created_at     timestamptz NOT NULL DEFAULT now(),
  opportunity_id int  REFERENCES opportunities(id),
  stakeholder_id int  REFERENCES stakeholders(id),
  role           text NOT NULL,
  channel        text NOT NULL DEFAULT 'email',
  subject        text,
  body           text,
  key_points     jsonb,
  status         text NOT NULL DEFAULT 'draft'        -- draft only — a human sends, this agent never auto-sends
);

-- ---------------------------------------------------------------------------
-- Seed — one focus deal: a large, open Negotiation-stage opportunity with
-- enough amount/stage/close_date/activity to give every stakeholder update
-- something concrete to say, plus 4 stakeholders spanning the four roles.
-- ---------------------------------------------------------------------------

INSERT INTO opportunities
  (name, account, owner_rep, stage, amount, created_date, close_date, last_activity_date, days_in_stage, champion_identified, competitor, next_step, pushed_count, activity_notes)
VALUES
  ('Globex — Enterprise Platform Renewal + Expansion', 'Globex', 'Sam Ortega', 'Negotiation', 268000,
   CURRENT_DATE - 75, CURRENT_DATE + 18, CURRENT_DATE - 3, 22, true, 'Initech',
   'Send redlined MSA back to Globex legal', 1,
   'Security review completed with no blocking findings. Legal exchanged a first redline on the MSA payment terms. Champion confirmed budget is approved for this fiscal year; procurement wants final pricing locked before their internal sign-off meeting next week.');

-- 4 stakeholders across roles for the focus deal.
INSERT INTO stakeholders (opportunity_id, name, role, email, sentiment) VALUES
  (1, 'Elena Vasquez', 'economic_buyer', 'elena.vasquez@globex.example', 'neutral'),
  (1, 'Marcus Chen',   'champion',       'marcus.chen@globex.example',   'positive'),
  (1, 'Priya Raman',   'technical',      'priya.raman@globex.example',   'neutral'),
  (1, 'Dave Okafor',   'procurement',    'dave.okafor@globex.example',   'at_risk');

COMMIT;

-- Quick verification view (focus deal + its stakeholders):
-- SELECT o.id AS opportunity_id, o.name, o.account, o.stage, o.amount, o.close_date, o.activity_notes,
--        s.id AS stakeholder_id, s.name AS stakeholder_name, s.role, s.email, s.sentiment
-- FROM opportunities o
-- JOIN stakeholders s ON s.opportunity_id = o.id
-- ORDER BY s.id;
