# Stakeholder Update Composer — Design (agent #7)

**Function:** Stakeholder Comms · **Repo:** `revops-stakeholder-comms` (public)
**Status:** ✅ System architecture & design + reference implementation — a complete, documented build you can deploy on your own stack (see setup in README). Clones the [reference RevOps template](https://github.com/santiagoceron10/revops-deal-review) (fetch → frame/score → local LLM reason → log → notify). Reuses the shared `opportunities` mock CRM table plus a new `stakeholders` table.

**Same stack as the rest of the series:** n8n (Docker) + Postgres (`revops` DB) + local Ollama `gemma3:4b`.

---

## 1. What the Stakeholder Comms agent does

Keeps every stakeholder on a deal in the loop, in the language they care about. For a given opportunity it pulls the deal state, recent activity, and the stakeholder map, and has the local LLM draft a **role-tailored update** for each stakeholder — a tight outcome/ROI note for the **economic buyer**, a momentum-plus-next-steps note for the **champion**, a detail/logistics note for **procurement/technical** — so the rep sends the right message to the right person instead of one generic blast.

**Trigger → Fetch deal + stakeholders → Frame context per stakeholder (code) → Draft update (local LLM) → Parse + Fallback → Log + Compose brief → Notify (mock)** — the same skeleton every agent in this series shares; only the SQL, the context-framing logic, and the prompt change.

## 2. Data (Postgres `revops`)

- **Reuse `opportunities`** — same shape as the reference agent, extended with an `activity_notes` column (a short recent-activity/notes summary standing in for real CRM activity or email history). Seeded with one **focus deal**: a large, open Negotiation-stage opportunity.
- **New `stakeholders`** — `id`, `opportunity_id`, `name`, `role` (`economic_buyer` / `champion` / `technical` / `procurement` / `user`), `email`, `sentiment` (`positive` / `neutral` / `at_risk`). Seeded with 4 stakeholders spanning the four core roles for the focus deal.
- **New `stakeholder_updates`** (output) — `id`, `created_at`, `opportunity_id`, `stakeholder_id`, `role`, `channel` (default `email`), `subject`, `body`, `key_points` (jsonb), `status` (default `draft`).

## 3. Logic (Code node — the part that changes)

`Frame Stakeholder Context` runs once for all input rows (the SELECT returns one row per stakeholder, each carrying the full deal snapshot via the join). It:

1. Builds one shared deal-snapshot object from the first row (name, account, stage, amount, close date, activity notes).
2. Builds the stakeholder list (name, role, sentiment) from all rows.
3. Emits **one output item per stakeholder**, each pairing the shared deal snapshot with that one stakeholder plus a fully-built prompt string — so the LLM step downstream frames each person individually.

**Swap-point (activity source):** `activity_notes` is a static seed column in this build. In production it would be assembled from real CRM activity or an email-thread summary (last N touches, call notes) instead of one seed field.

## 4. LLM reasoning (Ollama / gemma3:4b — the prompt that changes)

Each call gets the deal snapshot plus exactly one stakeholder (role + sentiment); requires **JSON only**:

```json
{ "updates": [
    { "stakeholder": "name", "role": "economic_buyer",
      "subject": "…", "body": "3–5 sentence tailored update",
      "key_points": ["2–3 bullets emphasized for this role"] } ] }
```

The array always contains exactly one object — the wrapper key (`updates`) is kept consistent across every per-stakeholder call so the parse step downstream doesn't need a different shape per role.

Role guidance baked into the prompt:

- `economic_buyer` → outcomes / ROI / timeline
- `champion` → momentum, what's needed to advance, make them look good internally
- `technical` / `procurement` → specifics, logistics, concrete next actions
- `user` → what changes for them day-to-day, any action needed

Low temperature (0.2); explicit instruction to **use only the deal facts provided — don't invent commitments, dates, or numbers**.

**Fallback:** on parse failure (missing/invalid JSON, missing `subject`/`body`), synthesize a plain templated update per stakeholder from the deal snapshot, so the run always completes.

## 5. Output

- **INSERT** one `stakeholder_updates` row per stakeholder (`key_points` cast to `jsonb`, `status = 'draft'`).
- **Compose Brief** — a Set node (`executeOnce`) that reads back every item inserted so far via `$items(...)` and assembles one readable brief: a deal header followed by one block per stakeholder (role, subject, body, key points, and whether it came from the LLM or the fallback).
- **Notify (MOCK)** — a NoOp node; the swap-point for "queue these as email drafts" or "hand off to the rep's mail tool." **Drafts only — a human sends, this agent never auto-sends.**

## 6. Illustrative behavior (NOT tests to run — placeholder)

- At-risk economic buyer → concise ROI + timeline reassurance, no fluff.
- Champion → momentum + "here's what we need from you to advance," supportive tone.
- Non-JSON LLM response → templated per-role fallback built from the deal snapshot.

## 7. Success criteria (authoring only)

- `stakeholders` + `stakeholder_updates` + an extended focus-deal `opportunities` seed, in an idempotent `revops-schema.sql`.
- 8-node workflow cloned from the reference template; the three core swap-points (FETCH / CONTEXT-FRAMING LOGIC / PROMPT) commented in the workflow JSON, plus the ACTIVITY-SOURCE and SEND-CHANNEL swap-points documented.
- Exported `stakeholder-comms-agent.workflow.json` + `revops-schema.sql`; published as the public `revops-stakeholder-comms` repo; added to the profile's "RevOps Agents" grouping.
- Updates are **drafts only** — the mock-notify is a queue-for-human-send swap-point, never an auto-send.
- **No execution / no testing** — this build was authored and reviewed statically, never run against a live database or model.

## 8. Out of scope

Real email sending, reply threading, cadence/scheduling, multi-deal batch processing, CRM activity ingestion — noted as roadmap for a future iteration.
