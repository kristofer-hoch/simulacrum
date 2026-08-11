# Planning Artifacts

Use this reference when generating Automation Hub idea plans, KPI metadata, input/output schemas, data source definitions, or application assignment plans. When a plan will become attached data documentation, emit the v2.0 data-documentation shape described in `data-documentation.md`.

## Required Plan Files

For offline review, generate at least:

- `Automation_Hub_Idea_Plan.json`
- `Automation_Hub_Idea_Plan.xlsx` or CSV equivalents when the user wants spreadsheet review

For live updates, additionally generate:

- `automation-hub-update-summary.csv`
- `automation-hub-update-summary.json`

Live idea creation must be performed with Automation Hub APIs. Spreadsheet and CSV files are review artifacts only and must not be used as the creation mechanism for this skill.

## Idea Plan Shape

Each idea record should include:

```json
{
  "automation_id": "CATEGORY-001",
  "automation_name": "Example Automation",
  "category_path": {
    "category_1": "Finance",
    "category_2": "Expense",
    "category_3": ""
  },
  "description": "Short process description.",
  "process_id": null,
  "idea_url_slug": "",
  "phase": "",
  "status": "",
  "date_submitted": "",
  "launch_date": "",
  "process_volumetry": {
    "source": "Automation Hub Detail Assessment",
    "fields": []
  },
  "execution_model": {
    "classification": "single_job",
    "confidence": "medium",
    "rationale": "Why this execution model fits.",
    "queueing_recommendation": "Run as one scheduled job or as independent transactions."
  },
  "applications": [
    {
      "application_name": "SAP Concur",
      "match_status": "existing_or_new",
      "assignment_scope": "idea"
    }
  ],
  "data_sources": [
    {
      "source_id": "finance_001_concur",
      "source_type": "application",
      "application": "SAP Concur",
      "data_object": "Expense Reports and Receipts",
      "location": "Concur: Expense report export/API",
      "mailbox": "",
      "owner_group": "Finance Operations",
      "usage": "Receipts and expense line details.",
      "confirmation_status": "proposed_to_confirm"
    }
  ],
  "input_schema": {},
  "output_schema": {},
  "business_process_specific_kpis": []
}
```

## Execution Models

Use only these labels:

- `single_job`: bounded scheduled or on-demand run that produces one consolidated result.
- `transactional`: queue-friendly process where each source item can be handled independently.

Map any "hybrid", "dispatcher/performer", or queue-splitting language to `transactional`.

## Data Sources and Applications

Separate data source inventory from Automation Hub application assignment.

- `source_type: application`: a concrete system such as Salesforce, Jira, Power BI, Ashby, Workday, SAP Concur, Microsoft Intune, or Microsoft Entra ID.
- `source_type: mailbox`: a shared mailbox or inbox; do not add as an Automation Hub application unless asked.
- `source_type: file_location`: a SharePoint, OneDrive, SFTP, or network folder; do not add as an Automation Hub application unless asked.
- `source_type: dashboard`: a dashboard location such as Power BI telemetry dashboards; assign the hosting app, e.g. Power BI.

When adding applications to Automation Hub ideas:

1. Normalize application names case-insensitively.
2. Reuse current Automation Hub application objects when names match.
3. Create minimal new application objects only when no match exists.
4. Assign applications to each idea/process according to that idea's category path.
5. Re-read each process and compare actual application names to the plan.

## Input Schema Guidance

Create JSON schemas that describe the data the automation consumes, not the UI form used to collect the idea.

Required conventions:

- Include `schema_name`, `schema_version`, `schema_type`, and `properties`.
- Include source lineage fields where useful, e.g. `source_system`, `source_record_id`, `source_exported_at`.
- Use realistic business field names from the process domain.
- Mark fields required only when a bot could not safely proceed without them.

Example:

```json
{
  "schema_name": "case_triage_input",
  "schema_version": "1.0",
  "schema_type": "transaction",
  "properties": {
    "case_id": { "type": "string" },
    "account_id": { "type": "string" },
    "case_priority": { "type": "string" },
    "case_created_at": { "type": "string", "format": "date-time" },
    "source_system": { "type": "string", "const": "Salesforce" }
  },
  "required": ["case_id", "case_priority", "source_system"]
}
```

## Output Schema Guidance

Output schemas should describe the artifact, system update, queue item, notification, or report produced by the automation.

Include:

- `status` or `outcome`
- target system fields such as `updated_record_id`, `created_ticket_id`, or `notification_id`
- exception fields such as `exception_type`, `exception_message`, `requires_human_review`
- KPI-friendly measures such as `records_processed`, `records_successful`, `records_failed`, `cycle_time_seconds`

## KPI Guidance

Automation Hub captures standard automation KPIs separately. Add business-process-specific KPIs that reflect process quality, timeliness, risk, or outcome.

Each KPI should include:

```json
{
  "kpi_name": "Case SLA Risk Reduction",
  "definition": "Percent of high-priority cases triaged before SLA threshold.",
  "calculation": "high_priority_cases_triaged_before_sla / high_priority_cases_triaged",
  "unit": "percent",
  "direction": "higher_is_better",
  "data_sources": ["Salesforce"],
  "reporting_grain": "weekly",
  "owner_group": "External Customer Support Operations"
}
```

Prefer 3 to 5 business KPIs per idea. Avoid generic KPIs already captured by Automation Hub unless they need a domain-specific definition.

## Spreadsheet Plan Tabs

When producing a workbook, include these tabs when possible:

- `Ideas`: one row per idea with core fields and category path.
- `Applications`: one row per idea/application assignment.
- `Data Sources`: one row per source.
- `Input Schemas`: one row per idea with JSON schema text or schema file path.
- `Output Schemas`: one row per idea with JSON schema text or schema file path.
- `KPIs`: one row per KPI.
- `Validation`: duplicate IDs, missing categories, missing applications, and warnings.
