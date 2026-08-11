---
name: automation-hub-ideas
description: Create, plan, enrich, document, or bulk update UiPath Automation Hub ideas using Automation Hub APIs. Use when Codex needs to work with Automation Hub idea intake, categories, applications, existing automations, Automation ID conventions, Detail Assessments, execution models, KPI metadata, input/output schemas, data sources, per-automation data documentation JSON files, document attachments, or live Automation Hub API updates. Do not use CSV import templates to create ideas.
---

# Automation Hub Ideas

## Core Rule

Confirm the UiPath organization and tenant before reading or writing Automation Hub data. If the user did not explicitly name the target org and tenant in the current task, inspect the active `uip.cmd login refresh --output json` session and ask for confirmation before any write. For read-only discovery, report the detected org and tenant before using the data.

Use the UiPath platform/auth path first. Raw Automation Hub REST is acceptable when the `uip` CLI does not expose the required Automation Hub surface.

## Standard Workflow

1. **Confirm target**
   - Run `scripts/export_automationhub_context.ps1` with `-ExpectedOrganization` and `-ExpectedTenant` when supplied.
   - If expected values are not supplied, read the login session and ask the user to confirm the detected organization and tenant before writes.

2. **Ingest Automation Hub context**
   - Categories: `GET /api/v1/categories`
   - Applications: `GET /api/v1/admin/applications?page=1&limit=1000`
   - Current automations: `GET /api/v1/processes?page={n}&limit=100`
   - Use `references/automation-hub-api.md` for endpoint notes and response-shape guidance.

3. **Understand Automation IDs**
   - Build a case-insensitive set from current automations.
   - Prefer explicit Automation ID fields such as `ovr-overview_auto_generated_id`, `automation_id`, or visible process display fields when available.
   - If the user has an ID convention, validate new IDs against it before import or API writes.
   - Never overwrite existing Automation IDs unless the user explicitly asks.

4. **Generate the idea plan**
   - Create an offline plan before import or live submission unless the user explicitly asks for immediate write and the target data is already prepared.
   - Include one record per idea with category path, Automation ID, name, description, phase/status targets, dates, execution model, applications, data sources, input schema, output schema, and KPIs.
   - Use only `single_job` and `transactional` for execution models. If a process needs queue-style item handling, classify it as `transactional`; do not use "hybrid", "dispatcher", or "performer" as execution model labels.
   - Use `references/planning-artifacts.md` for the plan contract, JSON shape, schema guidance, KPI guidance, and application assignment rules.

5. **Validate category association**
   - Every idea must have at least one valid Automation Hub category.
   - Match Category 1 and any supplied subcategories against live Automation Hub category IDs, not against stale local files.
   - If a category path is ambiguous or missing, stop and ask for the intended category path.

6. **Validate and add applications**
   - Reuse existing applications by normalized name when possible.
   - Treat data sources such as shared mailboxes and folder locations as data sources, not Automation Hub applications, unless the user explicitly wants them as applications.
   - Extract concrete applications from the generated plan's data sources and application list.
   - Associate applications at the idea/process level according to the idea's live Automation Hub category path.
   - For idea-level application assignment, update the process `applications` array and verify by re-reading the process.

7. **Create or update ideas**
   - For offline planning or review, produce JSON/CSV/XLSX artifacts first.
   - Create ideas only through Automation Hub APIs. Do not submit ideas through CSV import templates, browser UI form entry, or simulated UI clicks unless the user explicitly asks for a non-skill fallback.
   - Treat import templates as offline review artifacts only; never use them as the mechanism of record for creating Automation Hub ideas.
   - For live writes, make scripts idempotent: read existing objects first, reuse IDs, write progress after each item, and produce an audit file.

8. **Add data documentation**
   - When KPI data, input schemas, output schemas, applications, or data sources are generated for ideas, create one JSON document per automation idea and attach it to the matching live Automation Hub idea unless the user explicitly wants offline artifacts only.
   - Use the v2 Automation Data Information schema (`schema_version: "2.0"`): start from the current Automation Hub document structure and add `automation.idea_url_slug` plus top-level `process_volumetry`.
   - Keep input/output schemas at top-level `input_schema` and `output_schema`, and KPIs at `business_process_specific_kpis`. Do not emit the intermediate `automation_hub_idea`, `schemas`, or `business_kpis` fields for v2 documents.
   - Read Process Volumetry values from the live idea/detail assessment when available. If a field is unavailable, include it with `value: null` and a `notes` value explaining the gap.
   - Title each attached document `Automation Data Information - {AutomationID}`.
   - Treat document attachment as a live production write: prove one record first, skip duplicate titles on rerun, and verify through the process documents endpoint.
   - Use `references/data-documentation.md` for the JSON content contract, upload/link endpoints, document type details, and audit expectations.

9. **Verify**
   - Re-read updated automations after writes.
   - Report counts for updated, skipped, mismatched, and errored records.
   - Save an audit CSV/JSON with Automation ID, process ID, category path, applications, KPI plan status, schema plan status, data-document status, document ID/file ID when relevant, and verification status.

## Reusable Scripts

- `scripts/automationhub_common.ps1`: authentication/session guardrails and `Invoke-AutomationHubApi`.
- `scripts/export_automationhub_context.ps1`: exports org/tenant, categories, applications, automations, and detected Automation IDs to JSON.

When using these scripts against live Automation Hub, run them with approval for network access if the environment requires escalation.

## Safety Notes

- Writes to Automation Hub are production writes. Do one-record validation before bulk changes unless the exact operation has already been proven in the current thread.
- Preserve unrelated fields when saving a process: fetch the full process object, modify only the intended fields, then post the full object back.
- Automation Hub can return transient connection failures during bulk writes. Retry only failed records and verify final state with a fresh read.
- Do not expose bearer tokens, session tokens, cookies, or raw auth headers in final responses or audit files.
