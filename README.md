<!-- PUBLIC, publish-ready README for the `revops-stakeholder-comms` GitHub repo.
     At publish time this becomes the repo's README.md. Image paths point to assets/. -->

# Stakeholder Update Composer — an AI teammate that drafts the right message for every person on a deal

**Built by [SC Agentic Solutions](#about-sc-agentic-solutions) — we turn business bottlenecks into working AI automations.**

A late-stage deal usually has four or five people watching it, and they don't all want the same email. The economic buyer wants outcomes and ROI. The champion wants momentum and a clear ask. Procurement and the technical stakeholder want specifics and next actions. Reps default to one generic status blast — or worse, only update the person they talk to most — and the rest of the buying committee goes quiet right when alignment matters most.

This agent pulls a deal's current state plus its stakeholder map, and has a **local AI model** draft a **role-tailored update for each person** — one clear, grounded message per stakeholder, framed for what that role actually cares about.

It's the **seventh agent** in a series of small, focused RevOps automations, cloned from the same [reference template](https://github.com/santiagoceron10/revops-deal-review): fetch from the mock CRM, frame context in code, reason with a private local LLM, log the result, notify. Only the SQL, the context-framing logic, and the prompt change between agents.

> **Demo project — placeholder / scaffold.** This repo ships as a documented, unexecuted scaffold: a workflow file and a schema, authored and reviewed but never run. It's built the same way the rest of the series runs — [n8n](https://n8n.io) + PostgreSQL in Docker and a local [Ollama](https://ollama.com) model, **no cloud, no API keys, no data leaves your laptop** — but this particular build has not been started or tested end-to-end. See [Run it yourself](#run-it-yourself) if you want to stand it up.

![Stakeholder Update Composer — workflow blueprint](assets/blueprint.png)

## What it does

Point it at a deal with a stakeholder map and run it. For each stakeholder it:

1. **Frames context**: the deal snapshot (name, account, stage, amount, close date, recent activity) plus that one person's role and sentiment.
2. **Drafts a tailored update** with a local `gemma3:4b` model — a 3–5 sentence message plus 2–3 key points, written for that role.
3. **Logs** the draft to the database as a `stakeholder_updates` row (status `draft`).
4. **Notifies** — a mock step today, a one-node swap for queuing real email drafts tomorrow.

If the model ever returns something unparseable, the workflow **falls back** to a plain templated update built from the deal snapshot, so a run never breaks.

### Role-tailoring method

| Role | What the update emphasizes |
|------|------------------------------|
| `economic_buyer` | Outcomes, ROI, timeline — concise and outcome-oriented |
| `champion` | Momentum, and what they specifically need to do to help advance the deal |
| `technical` | Specifics, technical logistics, concrete next actions |
| `procurement` | Specifics, contract/terms/timing logistics, concrete next actions |
| `user` | What changes for them day-to-day, and any action needed from them |

The prompt is explicit that the model may use **only the deal facts provided** — it's told not to invent commitments, dates, or numbers.

### Drafts only — never auto-send

Every row lands in `stakeholder_updates` with `status = 'draft'`. The final step is a mock notify, standing in for "queue these as email drafts" or "hand them to the rep's mail tool." **A human always reviews and sends.** This agent never sends anything on its own — that's a deliberate design line, not a missing feature.

## How it works

```
Compose stakeholder updates (trigger)
  → Fetch deal + stakeholders (Postgres, joined)
  → Frame context per stakeholder (code — one item per person)
  → Draft tailored update (local LLM)
  → Parse + Fallback
  → Log draft update (Postgres)
  → Compose stakeholder brief
  → Notify (mock)
```

Built in **n8n**, a visual workflow tool, so the logic is transparent and editable without touching code. Three parts are the "swap-points" that change per agent in this series: **the SQL** (what you fetch), **the context-framing logic** (the Code node), and **the LLM prompt**. Two more are labeled as swap-points for a real deployment: the **activity source** (a seed column here, real CRM activity / email history in production) and the **send channel** (mock notify here, a real drafts queue or mail-tool integration later).

The reasoning step calls a **local** model over HTTP (`http://host.docker.internal:11434` — n8n-in-Docker reaching Ollama on the host), asking for strict JSON so the result parses cleanly. It's private and offline by design.

## Data

Reuses the `opportunities` table from the reference agent (extended with an `activity_notes` column for a short recent-activity summary), and adds:

- **`stakeholders`** — `id`, `opportunity_id`, `name`, `role` (`economic_buyer` / `champion` / `technical` / `procurement` / `user`), `email`, `sentiment` (`positive` / `neutral` / `at_risk`).
- **`stakeholder_updates`** — the output table: `id`, `created_at`, `opportunity_id`, `stakeholder_id`, `role`, `channel` (default `email`), `subject`, `body`, `key_points` (jsonb), `status` (default `draft`).

The seed is one focus deal — a large, open Negotiation-stage opportunity — with four stakeholders spanning all four core roles.

## Run it yourself

**Prerequisites:** [Docker](https://www.docker.com/products/docker-desktop/) and [Ollama](https://ollama.com) with the `gemma3:4b` model (`ollama pull gemma3:4b`).

```bash
# 1. Start Postgres (the mock CRM) and n8n on a shared network
docker network create sc-agentic
docker run -d --name n8n-postgres --network sc-agentic \
  -e POSTGRES_USER=n8n -e POSTGRES_PASSWORD=<choose-one> -e POSTGRES_DB=revops \
  -p 5432:5432 postgres:16
docker run -d --name n8n --network sc-agentic -p 5678:5678 \
  -v n8n_data:/home/node/.n8n docker.n8n.io/n8nio/n8n

# 2. Load the schema + seed (one focus deal + 4 stakeholders)
docker exec -i n8n-postgres psql -U n8n -d revops < revops-schema.sql

# 3. Make Ollama reachable from the n8n container (it must listen beyond localhost)
#    Set OLLAMA_HOST=0.0.0.0 and restart Ollama, then confirm from inside n8n:
docker exec n8n wget -qO- http://host.docker.internal:11434/api/tags
```

Then in n8n (`http://localhost:5678`): **Import from File → `stakeholder-comms-agent.workflow.json`**, create a Postgres credential (host `n8n-postgres`, port `5432`, db `revops`, user `n8n`, your password, SSL off) and select it on the two Postgres nodes, then run the **Compose stakeholder updates** trigger. Inspect the results in the `stakeholder_updates` table.

## Tech stack

n8n (workflow engine) · PostgreSQL (mock CRM) · Ollama + `gemma3:4b` (local, private reasoning) · Docker · designed and built with **Claude** — Claude (as orchestrator) designed the flow and this documentation; Claude Code (as executor) built the workflow, schema, and template.

See **[DESIGN.md](DESIGN.md)** for the full design — schema, prompt, and illustrative behavior.

## About SC Agentic Solutions

SC Agentic Solutions helps businesses go **from prototype to reality** with practical AI automations — the kind that save hours every week, not science projects. We design the workflow with you, build it, and hand you something that runs.

**Want an automation like this for your business?** Let's talk — reach out through GitHub.

---
*Part of the SC Agentic Demos portfolio — a growing set of AI-automation demos for business. This is agent #7 in the RevOps agent series.*
