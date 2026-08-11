# Automation Hub Data Documentation

Use this reference when a task generates or updates KPI metadata, input schemas, output schemas, applications, data sources, or Process Volumetry for Automation Hub ideas.

## v2 JSON Document Contract

Create one JSON file per automation idea using the v2 contract:

- `document_type`: always `automation_hub_data_information`.
- `schema_version`: always `2.0`.
- `generated_at`: ISO-8601 timestamp for the generated document.
- `automation`: Automation ID, name, process ID, `idea_url_slug`, category path, execution model, and description.
- `process_volumetry`: top-level object containing values read from the Automation Hub Detail Assessment.
- `applications`: concrete Automation Hub applications associated with the idea.
- `data_sources`: concrete systems, shared mailboxes, dashboards, folders, queues, APIs, or file locations used by the process.
- `primary_entities`: business entities handled by the process.
- `input_schema`: schema-like JSON describing inbound records, fields, types, required fields, examples, and source mapping.
- `output_schema`: schema-like JSON describing generated records, fields, destination mapping, and persistence location.
- `business_process_specific_kpis`: process-specific KPI definitions, unit, target direction, and definition.
- `validation`: counts and booleans that make quick review possible.

Do not use the intermediate schema fields `automation_hub_idea`, top-level `schemas`, or `business_kpis` for v2 documents. Place the process slug under `automation.idea_url_slug`.

Name files predictably, for example `{AutomationID}-data-information.json`.

Use `references/v2-data-documentation-schema.json` as the copyable base shape.

## Required Shape

```json
{
  "document_type": "automation_hub_data_information",
  "schema_version": "2.0",
  "generated_at": "string",
  "automation": {
    "automation_id": "string",
    "automation_name": "string",
    "process_id": "string",
    "idea_url_slug": "string",
    "category_path": {
      "category_1": "string",
      "category_2": "string",
      "category_3": "string"
    },
    "execution_model": {
      "classification": "single_job | transactional",
      "confidence": "string",
      "rationale": "string",
      "queueing_recommendation": "string"
    },
    "description": "string"
  },
  "process_volumetry": {
    "source": "Automation Hub Detail Assessment",
    "fields": [
      {
        "field_name": "string",
        "question_text": "string",
        "value": "string | number | boolean | null",
        "unit": "string",
        "source_assessment": "string",
        "source_section": "string",
        "notes": "string"
      }
    ]
  },
  "applications": [
    {
      "application_name": "string",
      "assignment_scope": "string",
      "source": "string"
    }
  ],
  "data_sources": [
    {
      "source_id": "string",
      "source_type": "string",
      "application": "string",
      "data_object": "string",
      "location": "string",
      "mailbox": "string",
      "owner_group": "string",
      "usage": "string",
      "confirmation_status": "string"
    }
  ],
  "primary_entities": [
    "string"
  ],
  "input_schema": {
    "schema_name": "string",
    "schema_version": "string",
    "schema_type": "string",
    "sources": [
      "string"
    ],
    "records": [
      {
        "name": "string",
        "description": "string",
        "grain": "string"
      }
    ],
    "fields": [
      {
        "name": "string",
        "type": "string",
        "required": true,
        "description": "string",
        "examples": []
      }
    ]
  },
  "output_schema": {
    "schema_name": "string",
    "schema_version": "string",
    "schema_type": "string",
    "destinations": [
      "string"
    ],
    "records": [
      {
        "name": "string",
        "description": "string",
        "grain": "string"
      }
    ],
    "fields": [
      {
        "name": "string",
        "type": "string",
        "required": true,
        "description": "string",
        "examples": []
      }
    ]
  },
  "business_process_specific_kpis": [
    {
      "name": "string",
      "definition": "string",
      "unit": "string",
      "target_direction": "string"
    }
  ],
  "validation": {
    "has_input_schema": true,
    "has_output_schema": true,
    "kpi_count": 0,
    "application_count": 0,
    "data_source_count": 0
  }
}
```

## Process Volumetry Rules

Read Process Volumetry from the live idea/detail assessment rather than inventing values. Preserve the source field name or question text when available. If a volumetry field is unavailable, include it with `value: null` and a `notes` value explaining the gap.

## Automation Hub Attachment Rules

Attach each JSON file to the matching live Automation Hub idea unless the user explicitly asks for offline-only artifacts.

Use these conventions:

- Document title: `Automation Data Information - {AutomationID}`
- Document description: `KPI, input schema, output schema, applications, data source, and Process Volumetry metadata generated by Codex.`
- File upload type: `process_document`
- Document type: `Misc.` / `MISC` / `document_type_id = 9` when the tenant file type list matches this value.

Always fetch file types first with `GET /api/v1/filetypes` instead of hard-coding if the tenant has not been checked in the current run.

## Endpoint Pattern

The Automation Hub UI uploads the file first, then creates a document record.

1. Upload JSON:

   `POST /api/v1/upload/file?process_id={process_id}`

   Use multipart form data:

   - `file`: the JSON file
   - `type`: `process_document`

2. Link uploaded file to process documents:

   `POST /api/v1/processes/slug/{process_slug}/documents`

   Body shape:

   ```json
   {
     "process_id": 52,
     "file_id": 34,
     "document_title": "Automation Data Information - CLIENTSUCCESS-001",
     "document_description": "KPI, input schema, output schema, applications, data source, and Process Volumetry metadata generated by Codex.",
     "embed_link": "",
     "document_type_id": 9,
     "file": { "file_id": 34 },
     "file_type": {
       "file_type_id": 9,
       "file_type_name": "Misc.",
       "file_type_key": "MISC",
       "allow_embed_link": 1
     }
   }
   ```

3. Verify:

   `GET /api/v1/processes/slug/{process_slug}/documents`

   Match by exact `document_title`. The older process detail endpoint may not echo document records reliably; prefer the slug documents endpoint for verification.

## Idempotency And Audit

Before uploading, read existing documents for the process slug and skip if the exact title already exists.

For bulk runs, write CSV and JSON audit files with:

- Automation ID
- Automation name
- Process ID
- Process slug
- File path
- status: `Created`, `SkippedExisting`, or `Error`
- file ID
- document ID
- message

After writes, perform a separate readback verification and write a second audit with `Verified`, `Missing`, or `Error`.

Never store signed temporary download URLs, bearer tokens, session tokens, cookies, or raw auth headers in generated audit files.
