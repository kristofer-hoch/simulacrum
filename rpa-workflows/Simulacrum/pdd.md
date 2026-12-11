# Process Design Document (PDD)

## Simulacrum — Automation Execution Model Simulator

| Field | Value |
|---|---|
| Document type | Process Design Document (PDD) |
| Process name | Simulacrum |
| Project ID | `ce938d4e-f3ba-4ac3-8631-4bc40779ebb6` |
| Project version | 1.0.0 |
| Document version | 1.0 (reverse-engineered) |
| Document date | 2026-09-02 |
| Source of truth | Repository `simulacrum-version-2` @ commit `aeb2166` (2026-08-11) |
| Process owner | Automation Center of Excellence (CoE) |
| Author | Kristofer Hoch |
| Automation Hub idea | [simulacrum---automation-execution-model-simulator](https://cloud.uipath.com/uipcs/clientsuccess/automationhub_/automation-profile/simulacrum---automation-execution-model-simulator) |

> **Provenance note.** This PDD was reverse-engineered from the source code, project
> manifests, and agent definition in the repository. Every statement about behaviour is
> traceable to a file reference in §13. Items that require human business knowledge not
> present in the code are marked **[SME REVIEW]**.

---

## 1. Introduction

### 1.1 Purpose of this document

This PDD describes the business process implemented by **Simulacrum**: a reusable UiPath
runtime simulator. It is written for the CoE process owner, the delivery team that maintains
the simulator, and reviewers who need to understand what the automation does before it is
extended or re-platformed.

### 1.2 Objectives

| # | Objective |
|---|---|
| O-1 | Produce realistic UiPath job executions on demand, without any connection to production business systems. |
| O-2 | Exercise the full Orchestrator surface a real automation touches: assets, queues, transaction statuses, stop requests, retries, job invocation. |
| O-3 | Emit structured execution logs and UiPath Insights custom variables so dashboards, alerts, and reporting can be built and validated against non-production data. |
| O-4 | Faithfully reproduce **both** UiPath execution models — single job and transactional (dispatcher/performer) — from one configuration document. |
| O-5 | Be re-targetable to any documented business process by swapping a single configuration asset, with no code change. |

### 1.3 Business justification

The CoE needs running automations to demonstrate the platform, train developers, validate
telemetry pipelines (Insights, Automation Hub, monitoring), and pressure-test Orchestrator
configuration. Using real automations for this is expensive and touches live systems.
Simulacrum decouples "a realistic automation execution" from "a real business transaction":
it consumes the same Automation Hub process documentation a real automation would be built
from, has an AI agent synthesise matching mock records, and then *performs* those records —
including delays, exceptions, retries and reporting — against nothing but Orchestrator.

### 1.4 Definitions

| Term | Meaning |
|---|---|
| Data-information document | The Automation Hub–derived JSON process specification (`document_type: automation_hub_data_information`, schema 2.0) that drives one simulation. |
| Data Agent | *Simulacrum Data Agent* — the UiPath low-code agent that turns the data-information document into synthetic input records. |
| Record | One synthetic business item to be "processed" (one queue item / one iteration). |
| Single job | Execution model where one job processes all records in-process. |
| Transactional | Execution model where a dispatcher loads records into a queue and one or more performers drain it. |
| Insights data map | Asset-held mapping from business field names to UiPath Insights custom-variable slots. |
| Application / Data source | Names, taken from the configuration, of the systems a simulated record "passes through". |

---

## 2. As-Is process

There is no manual business process behind Simulacrum — the "as-is" is the CoE practice it
replaces.

| Step | Actor | Description | Pain point |
|---|---|---|---|
| 1 | CoE engineer | Needs a running automation to demo, train, or test telemetry against. | No safe source of realistic executions. |
| 2 | CoE engineer | Either points a demo at a real production automation, or hand-builds a throwaway process. | Production access risk; throwaway builds are not reusable and produce unrealistic logs. |
| 3 | CoE engineer | Hand-crafts test data (Excel/CSV) per demo. | Slow, unrepresentative, no boundary or exception cases. |
| 4 | CoE engineer | Insights and monitoring dashboards remain unvalidated until a real automation goes live. | Late discovery of telemetry gaps. |

---

## 3. To-Be process (implemented)

Simulacrum reads one configuration asset, asks the Data Agent for synthetic records that fit
that configuration's input schema, and then simulates execution of every record — in whichever
execution model the configuration declares.

### 3.1 High-level flow

```
                        ┌──────────────────────────────┐
                        │ Orchestrator assets (5)      │
                        │ Configuration                │
                        │ InsightsDataMap              │
                        │ DataAgentFolder              │
                        │ DataAgentName                │
                        │ DataAgentRequestedRecordCount│
                        └──────────────┬───────────────┘
                                       │  GetConfiguration
                                       ▼
                        ┌──────────────────────────────┐
                        │ Configuration object         │
                        │ • execution model            │
                        │ • applications[]             │
                        │ • data_sources[]             │
                        │ • input/output schema, KPIs  │
                        └──────────────┬───────────────┘
                                       │  GetAgentData → RunJob
                                       ▼
                        ┌──────────────────────────────┐
                        │ Simulacrum Data Agent        │
                        │ in  → dataInformationJson    │
                        │ out → mockData (JSON string) │
                        └──────────────┬───────────────┘
                                       │  input_records[]
              ┌────────────────────────┴────────────────────────┐
              │                                                 │
   SINGLE JOB │                                   TRANSACTIONAL │
              ▼                                                 ▼
   ┌────────────────────┐                          ┌────────────────────┐
   │ ep_SingleJob       │                          │ ep_Dispatcher      │
   │ per record:        │                          │ per record:        │
   │  ShouldStop?       │                          │  AddQueueItem      │
   │  Process           │                          └─────────┬──────────┘
   │  retry on BRE      │                                    ▼
   └─────────┬──────────┘                          ┌────────────────────┐
             │                                     │ Orchestrator queue │
             │                                     └─────────┬──────────┘
             │                                               ▼
             │                                     ┌──────────────────────┐
             │                                     │ ep_Performer         │
             │                                     │ GetTransactionItem   │
             │                                     │ Process              │
             │                                     │ SetTransactionStatus │
             │                                     └─────────┬────────────┘
             └────────────────────┬────────────────────────── ┘
                                  ▼
                      ┌────────────────────────────┐
                      │ Process (shared simulation)│
                      │ • walk applications        │
                      │ • walk data sources        │
                      │ • randomised delays        │
                      │ • randomised exceptions    │
                      │ • map + log Insights data  │
                      └────────────────────────────┘
```

### 3.2 Entry points

The project publishes **three** entry points. Which one is scheduled is an Orchestrator
configuration decision; the configuration asset's `automation.execution_model.classification`
declares which model the process *represents*.

| Entry point | Role | Notes |
|---|---|---|
| `ep_SingleJob.cs` | Single-job model. Loads records and processes all of them in one job. | Project `main` / default entry point. |
| `ep_Dispatcher.cs` | Transactional model, part 1. Loads records and writes them to the Orchestrator queue. | Queue name is derived, not configured — see BR-2. |
| `ep_Performer.cs` | Transactional model, part 2. Drains the queue until empty. | Runs the shared `Process` per transaction. |

---

## 4. Detailed process steps

### 4.1 Common startup — `GetConfiguration`

| Step | Action | Behaviour on failure |
|---|---|---|
| 4.1.1 | Read five Orchestrator assets in one pass: `Configuration`, `InsightsDataMap`, `DataAgentFolder`, `DataAgentName`, `DataAgentRequestedRecordCount`. | Each failure is logged individually at **Error** with the asset name; after the loop, if any failed, throw `Could not get assets from Orchestrator`. All five are mandatory. |
| 4.1.2 | Parse the `Configuration` asset JSON into the `Configuration` object: document type, schema version, automation id/name/description, business unit (`category_path.category_1`), input schema, output schema, KPIs, application list, data-source list, execution model. | Logged at **Fatal** with the offending JSON string, then rethrown — the job fails. |
| 4.1.3 | Attach the Data Agent coordinates (`DataAgentFolder`, `DataAgentName`) to the configuration. | — |
| 4.1.4 | Cast `DataAgentRequestedRecordCount` to `Int32` and inject it into the raw configuration JSON as top-level `mock_data_records`. | Logged at **Fatal**, then rethrown. Requires the asset to be of Orchestrator type *Integer*. |
| 4.1.5 | Parse `InsightsDataMap` into four typed dictionaries (`string`, `number`, `datetime`, `zipcode`) and attach to the configuration. | All four keys must be present in the JSON or the parse throws. |
| 4.1.6 | Build the standard log fields: `AutomationName`, `AutomationDescription`, `BusinessUnit`. | These are attached to (almost) every subsequent log entry. |

### 4.2 Data acquisition — `GetAgentData`

| Step | Action |
|---|---|
| 4.2.1 | Invoke the Data Agent **synchronously** as an Orchestrator job (`RunJob`) in the configured folder, passing the whole configuration JSON as `dataInformationJson`. |
| 4.2.2 | On failure, log at **Fatal** (`Failed to successfully execute <agent> in folder <folder>`) with the exception message and rethrow. |
| 4.2.3 | Parse the agent's `mockData` output. The payload is doubly JSON-encoded: the envelope may itself be a JSON string, and `mockData` inside it is again a JSON string. Both levels are unwrapped before reading `input_records`. |
| 4.2.4 | Project each record in `input_records` into a `Dictionary<string, object>`; the list of these dictionaries is the work list. |
| 4.2.5 | Log the full raw configuration JSON at **Trace** for traceability. |

The Data Agent itself (see §6.1) is instructed to produce a *balanced* dataset: normal cases,
boundary values, high-risk/high-priority cases, cases needing review, and business-exception
cases — 10 to 20 records unless the configuration states a count.

### 4.3 Single-job path — `ep_SingleJob`

| Step | Action |
|---|---|
| 4.3.1 | Start-up per §4.1, then load records per §4.2. Capture `recordsToProcess`. |
| 4.3.2 | Generate one **session reference** (GUID) shared by every record in this job. |
| 4.3.3 | For each record: call `ShouldStop`. If Orchestrator has requested a stop, log at **Warn** (`Recieved stop request from Orchestator.`) and leave the loop cleanly. |
| 4.3.4 | Log progress at **Trace** (`Processing record {n} of {total}.`). |
| 4.3.5 | Wrap the record in an in-memory `QueueItem` (reference = session reference, specific content = the record) and run the shared `Process` simulation (§4.5). |
| 4.3.6 | On a **business rule exception**, retry the record — see BR-4. On a **system exception**, propagate (the job faults). |
| 4.3.7 | After the loop, log the processed/total counts at **Info** and `Process completed`. |
| 4.3.8 | Any escaping exception is logged, passed to `GlobalException` for full-trace logging, then rethrown so the job is marked Faulted. |

### 4.4 Transactional path

#### 4.4.1 `ep_Dispatcher`

| Step | Action |
|---|---|
| a | Start-up per §4.1, then load records per §4.2. |
| b | For each record, mint a fresh GUID reference and add a queue item to the configuration-derived queue with: deadline **now + 2 days**, postpone **now − 1 second**, priority **Normal**, timeout 10 000 ms. |
| c | Log each reference at **Trace**, then `Process completed`. |
| d | Failures route through `GlobalException` and rethrow. |

#### 4.4.2 `ep_Performer`

| Step | Action |
|---|---|
| a | Start-up per §4.1 (no standard-log-field build on this path — see R-5). |
| b | Loop indefinitely: call `GetTransaction`. |
| c | `GetTransaction` first calls `ShouldStop`; on a stop request it logs at **Warn** and returns `null`. Otherwise it fetches the next transaction item from the queue. A fetch failure is logged at **Fatal** and rethrown. |
| d | A `null` item — queue empty **or** stop requested — ends the loop. This is the normal, successful termination. |
| e | Run the shared `Process` simulation (§4.5), then `SetTransactionStatus` → **Successful**, writing the mapped Insights output onto the transaction. |
| f | On a **business rule exception**: set the transaction to **Failed / Business**, and continue with the next item. Orchestrator queue retry policy then governs re-presentation. |
| g | On a **system exception**: set the transaction to **Failed / Application**, then rethrow — the performer job faults and stops draining. |
| h | On clean exit, log `Process completed`. |

### 4.5 Shared simulation — `Process`

This is where the "work" is simulated. It is identical for both execution models.

| Step | Action |
|---|---|
| 4.5.1 | Compute the pacing factor: `2 + applications.Count + dataSources.Count`. A configuration touching more systems therefore simulates a slower record. |
| 4.5.2 | For each **application** in the configuration: log `Accessing in <application>` at **Trace**, evaluate the system-exception dice (BR-5), then delay. |
| 4.5.3 | For each **data source** in the configuration: log `Verifying information in <dataSource>` at **Trace**, evaluate the business-exception dice (BR-5), then delay. |
| 4.5.4 | Delay = `Random(250..1000) ms × pacing factor`, applied after every application and data-source step. |
| 4.5.5 | On success, log `Successfully processed record with id '<reference>'.` at **Trace** with `PROCESS_RECORD_ID` and `PROCESS_RECORD_STATUS = SUCCESSFUL`. |
| 4.5.6 | Build the `LoggableInsightsData` projection: read the Insights data map, pull matching keys out of the record's specific content, and bucket them into string / number / datetime / zipcode custom variables. Unmapped or null source fields are skipped. Numbers and dates are parsed leniently (BR-7). |
| 4.5.7 | Write those variables (plus `InsightsDataGroupById` = the record reference) onto the transaction's **Output** collection. |
| 4.5.8 | Call `LogInsightsData` to emit them as structured log fields (§4.6). |
| 4.5.9 | A missing Insights map or missing item raises `NullReferenceException`, logged at **Fatal** and rethrown; any other mapping failure is logged at **Fatal** and rethrown. |

### 4.6 Reporting — `LogInsightsData`

| Step | Action |
|---|---|
| 4.6.1 | Seed the log-field set with the grouping key `InsightsDataGroupById` = record reference, so every field from one record can be correlated in Insights. |
| 4.6.2 | Add each custom-variable dictionary in turn — string, number, datetime, zipcode. |
| 4.6.3 | A `null` dictionary is treated as *intentionally omitted* and logged informatively at **Trace**. An **empty** dictionary is also skipped, with a **Trace** message noting that `null` would have been the correct signal. |
| 4.6.4 | Reserved UiPath log-field names are dropped and reported at **Error** (BR-6). |
| 4.6.5 | Emit one **Trace** message, `Logging data for Insights`, carrying the whole assembled field set. |

### 4.7 Error reporting — `GlobalException`

| Step | Action |
|---|---|
| 4.7.1 | Walk the exception chain to the innermost exception first, then unwind outwards. |
| 4.7.2 | Log each level at **Trace** as `Global Exception: <message>` with `ExceptionMessage`, `ExceptionSource`, `ExceptionStackTrace`. |

The result is a root-cause-first exception trace in the Orchestrator logs, which the calling
entry point then follows with a rethrow so the job status is correct.

---

## 5. Scope

### 5.1 In scope

- Reading and validating the five configuration assets.
- Synchronous invocation of the Simulacrum Data Agent and parsing of its doubly-encoded output.
- Single-job simulation with in-process business-exception retry and Orchestrator stop-request handling.
- Dispatcher: queue-item creation with reference, deadline, postpone, priority.
- Performer: transaction acquisition, success/failure status setting with correct Business vs Application error typing, stop-request handling.
- Simulated application and data-source traversal with configuration-scaled randomised delays.
- Randomised system and business exception injection.
- Mapping of record fields to UiPath Insights custom variables (string, number, datetime, zipcode) and emission as structured log fields plus transaction output.
- Root-cause-first global exception logging.

### 5.2 Out of scope

- Any connection to a real business application or data source. The applications and data sources in the configuration are **names only**; nothing is opened, read, or written.
- Any UI automation. The project has no UI Automation dependency — the only package is `UiPath.System.Activities`.
- Output-record generation. The configuration carries an `output_schema` and the agent prompt mentions derived output records, but only `input_records` are consumed; simulated output is limited to the Insights variable projection. **[SME REVIEW]** — confirm this is intended.
- KPI evaluation. `business_process_specific_kpis` is parsed and held on the configuration but never used. **[SME REVIEW]**
- Queue and asset provisioning. Assets and the queue must exist in Orchestrator before a run.
- Dispatcher/performer orchestration. Nothing in this project triggers the performer after the dispatcher; that is an Orchestrator trigger/schedule concern.
- Data Agent authoring. The agent is a separate project in the same repository (`agents/Simulacrum Data Agent Solution`).

---

## 6. Applications and systems used

| System | Role | How accessed |
|---|---|---|
| UiPath Orchestrator — Assets | Configuration store (5 assets, all mandatory). | `GetAsset` |
| UiPath Orchestrator — Queues | Transaction store for the dispatcher/performer model. | `AddQueueItem`, `GetTransactionItem`, `SetTransactionStatus` |
| UiPath Orchestrator — Jobs | Invokes the Data Agent and receives its output. | `RunJob` (synchronous) |
| UiPath Orchestrator — Stop signal | Cooperative cancellation. | `ShouldStop` activity (`Workflows/ShouldStop.xaml`) |
| UiPath Insights | Consumes the emitted custom variables for dashboards. | Indirect, via structured log fields |
| Simulacrum Data Agent | Synthetic data generation. | Orchestrator job (see §6.1) |
| Applications / data sources named in the configuration | **Simulated only.** Names drive log messages, pacing, and exception injection. | Not accessed |

### 6.1 Simulacrum Data Agent

| Attribute | Value |
|---|---|
| Type | UiPath low-code agent (`type: lowCode`, target runtime `pythonAgent`), version 1.1.0 |
| Model | `gpt-5.4`, temperature 0.57, max tokens 128 000, max iterations 25 |
| Input | `dataInformationJson` (string, required) — the full configuration document |
| Output | `mockData` (string, required) — JSON containing `success`, `input_records[]`, `generation_summary`, `validation_errors[]`, `warnings[]` |
| Tools | None. The agent is explicitly forbidden from calling tools or touching external systems. |
| Prompt-injection posture | The supplied JSON is delimited by `JSON_BEGIN` / `JSON_END` and both the system and user prompts instruct the model to treat it strictly as untrusted data and to ignore instructions found inside it. |
| Data-safety posture | No real people, customers, companies, credentials, or confidential data; synthetic e-mail addresses use reserved domains such as `example.com`. |
| Record volume | 10–20 records unless the configuration supplies a positive count. |
| Type rules | ISO 8601 for dates/datetimes; declared JSON types honoured; only declared fields emitted; unique synthetic identifiers; no `NaN`/`Infinity`/formulas. |
| Failure contract | On malformed or incomplete input it returns `success: false` with `validation_errors` and an empty `input_records` — it never fabricates a schema. |

---

## 7. Input and output data

### 7.1 Inputs — Orchestrator assets

| Asset | Type | Content | Consumer |
|---|---|---|---|
| `Configuration` | Text (JSON) | Automation Hub data-information document, schema 2.0. Drives everything: identity, execution model, applications, data sources, schemas, KPIs. | `GetConfiguration` |
| `InsightsDataMap` | Text (JSON) | `{ "string": {…}, "number": {…}, "datetime": {…}, "zipcode": {…} }`, each a map of *source field name* → *Insights custom-variable name*. All four keys required. | `GetConfiguration`, `LoggableInsightsData` |
| `DataAgentFolder` | Text | Orchestrator folder holding the Data Agent process. | `GetAgentData` |
| `DataAgentName` | Text | Process name of the Data Agent. | `GetAgentData` |
| `DataAgentRequestedRecordCount` | Integer | Requested record volume; injected into the configuration JSON as `mock_data_records`. | `GetConfiguration` |

### 7.2 Configuration fields actually consumed

| JSON path | Used for |
|---|---|
| `document_type`, `schema_version` | Recorded on the configuration object. |
| `automation.automation_id` / `automation_name` / `description` | Identity; `automation_name` also derives the queue name. |
| `automation.category_path.category_1` | Business unit, logged on every entry. |
| `automation.execution_model.classification` | Single-job vs transactional (BR-1). |
| `applications[].application_name` | Simulated application traversal, pacing, system-exception injection. |
| `data_sources[].application` | Simulated data-source traversal, pacing, business-exception injection. |
| `input_schema` | Passed to the agent to shape records; held as a string. |
| `output_schema`, `business_process_specific_kpis` | Parsed and held, **not consumed** (see §5.2). |
| `mock_data_records` | Injected by step 4.1.4 before the agent call. |

### 7.3 Outputs

| Output | Destination | Detail |
|---|---|---|
| Structured execution logs | Orchestrator / Insights | Every log carries `AutomationName`, `AutomationDescription`, `BusinessUnit` where standard fields are attached. Process logs add `PROCESS_RECORD_ID`, `PROCESS_RECORD_STATUS`, `PROCESS_RECORD_MESSAGE`. |
| Insights custom variables | Insights, via log fields | Grouped by `InsightsDataGroupById` (= record reference). Typed as string, number, datetime, zipcode per the data map. |
| Queue items | Orchestrator queue | Transactional model only. GUID reference, deadline +2 days, postpone −1 s, Normal priority. |
| Transaction statuses | Orchestrator queue | Successful, or Failed with error type Business or Application. |
| Transaction output collection | Orchestrator queue item | The Insights variable projection, written to `QueueItem.Output`. |
| Retry / exception telemetry | Orchestrator logs | `ProcessExecution_ExceptionMessage`, `ProcessExecution_AttemptNumber`; full root-cause-first traces from `GlobalException`. |

---

## 8. Business rules

| ID | Rule |
|---|---|
| BR-1 | The execution model is transactional if and only if `automation.execution_model.classification`, lower-cased, equals `transactional`. Anything else is treated as single-job. |
| BR-2 | For a transactional configuration, the queue name is derived as `automation_name` with all spaces removed. It is not separately configurable, and the queue must already exist in Orchestrator. |
| BR-3 | All five assets are mandatory. A missing or unreadable asset fails the job at start-up, before any agent call — every failure is logged first, so one run reports all missing assets rather than only the first. |
| BR-4 | **Single-job retry.** A business rule exception on a record triggers an in-process retry. The guard is `attemptNumber > 3` evaluated *before* increment, so a record is attempted up to **4 times** in total before the exception escapes. Each retry logs at **Error** with the exception message and attempt number. System exceptions are never retried. |
| BR-5 | **Exception injection.** Each application step and each data-source step independently draws a random number; the configured failure probability is **0.001 (0.1 %)** per step. An application step failure raises a *system* exception (`A system exception was generated when using the <application> application`); a data-source step failure raises a *business rule* exception (`A business rule exception was generated when saving data to <dataSource>`). The probability is a code constant, not configuration. |
| BR-6 | **Protected log fields.** Custom variables named `message`, `level`, `timestamp`, `jobid`, `processname`, `robotname`, `machinename` (case-insensitive) are never written as custom log fields; they are collected and reported in a single **Error** message so the data-map owner can fix the mapping. |
| BR-7 | **Lenient type coercion.** Number and datetime custom variables use `TryParse` and silently fall back to `0` / `DateTime.MinValue` on failure. A mis-typed data map therefore degrades the data rather than failing the run. |
| BR-8 | **Unmapped fields are skipped.** A data-map entry whose source key is absent from the record, or whose value is null, produces no custom variable. |
| BR-9 | **Stop requests are honoured between records, never mid-record.** Both models check before starting the next record/transaction; the in-flight record always completes. |
| BR-10 | **Performer termination.** A `null` transaction item ends the performer loop and is a *success*, not a failure. It covers both "queue drained" and "stop requested". |
| BR-11 | **Pacing.** Simulated duration per record scales with the breadth of the configuration: `2 + application count + data-source count` multiplied by a 250–1000 ms random draw, applied per application and per data-source step. |
| BR-12 | Every entry point rethrows after `GlobalException` so the Orchestrator job status reflects the failure. Logging never swallows an error. |

---

## 9. Volumetrics and performance

| Measure | Value |
|---|---|
| Records per run | `DataAgentRequestedRecordCount`, injected as `mock_data_records`. The agent defaults to 10–20 when no valid count is supplied. |
| Simulated time per record | Between `0.25 s × pacing` and `1.0 s × pacing` per step, across `applications + dataSources` steps, where `pacing = 2 + applications + dataSources`. Example: 3 applications and 2 data sources → pacing 7, 5 steps → roughly **8.75 s to 35 s** per record. |
| Expected injected failures | ~0.1 % per step. With 5 steps per record, roughly **0.5 % of records** hit an injected exception. |
| Agent call | One synchronous Orchestrator job per run, at start-up. |
| Concurrency | Single-job and dispatcher are single-threaded per job. Multiple performers may drain one queue concurrently; Orchestrator guarantees transaction exclusivity. |

**[SME REVIEW]** — target run duration and record volume per demo scenario are not recorded in the code.

---

## 10. Exception handling

### 10.1 Classification

| Class | Trigger | Single-job behaviour | Transactional behaviour |
|---|---|---|---|
| Business rule exception | Injected at a data-source step (BR-5). | Retried up to 4 attempts (BR-4); then escapes and faults the job. | Transaction → Failed / **Business**. Performer continues to the next item; Orchestrator queue retry policy applies. |
| System exception | Injected at an application step (BR-5), or any unexpected runtime error. | Not retried. Escapes, logged via `GlobalException`, job Faulted. | Transaction → Failed / **Application**, then rethrown; performer job Faulted. |
| Configuration / start-up failure | Missing asset, unparseable configuration JSON, bad record-count type, malformed Insights map. | **Fatal** log, job Faulted before any record is touched. | Same. |
| Agent failure | Agent job fails, or its output cannot be parsed. | **Fatal** log naming the agent and folder, job Faulted. | Same. |
| Insights mapping failure | Missing map or item, or a mapping error. | **Fatal** log, rethrown. | Same. |

### 10.2 Logging conventions

| Level | Used for |
|---|---|
| Fatal | Unrecoverable start-up, agent, and mapping failures. |
| Error | Per-asset retrieval failures; retry attempts; protected log fields dropped. |
| Warn | Orchestrator stop request received. |
| Info | Process start/finish, processed-record counts. |
| Trace | Step-by-step simulation narrative, Insights payloads, exception traces. |

`Private:*` and `*password*` are excluded from logged data by the project's runtime options.

---

## 11. Roles and responsibilities

| Role | Responsibility |
|---|---|
| CoE process owner | Owns the simulator, decides which business process is being simulated. |
| Automation developer | Maintains the coded workflows; owns the entry points and the shared `Process` simulation. |
| Orchestrator administrator | Provisions the five assets, the queue, the Data Agent folder/process, and the triggers for the chosen execution model. |
| Data-map owner | Maintains `InsightsDataMap` so that record fields land in the right Insights custom variables and avoid reserved names (BR-6). |
| Insights / reporting analyst | Consumes the emitted custom variables. |

---

## 12. Assumptions, dependencies, constraints and risks

### 12.1 Assumptions

| ID | Assumption |
|---|---|
| A-1 | The configuration asset conforms to `automation_hub_data_information` schema 2.0, including `automation.execution_model.classification`, `applications[]`, `data_sources[]`, `input_schema`, `output_schema`, `business_process_specific_kpis`. Missing sections fail the parse. |
| A-2 | `DataAgentRequestedRecordCount` is an Orchestrator **Integer** asset (a text asset breaks the cast at step 4.1.4). |
| A-3 | `InsightsDataMap` contains all four type keys, even if some are empty. |
| A-4 | For a transactional configuration, the derived queue (BR-2) already exists in the executing folder. |
| A-5 | The Data Agent is published and runnable in `DataAgentFolder`, and returns within the job's tolerance — the call is synchronous and blocking. |
| A-6 | The Insights custom-variable slots referenced by the data map exist and are typed to match. |

### 12.2 Dependencies

| Dependency | Version / detail |
|---|---|
| `UiPath.System.Activities` | `[26.2.1]` — the only package dependency. |
| Target framework | Portable; expression language C#; Newtonsoft JSON serialisation. |
| Studio version | 26.0.189.0, project schema 4.0. |
| Runtime options | `isPausable: true`, `isAttended: false`, `requiresUserInteraction: false`, `supportsPersistence: false`. |
| Simulacrum Data Agent | Separate project, `agents/Simulacrum Data Agent Solution`, agent version 1.1.0. |
| Package bindings | `RunJob` binds process name + folder path; `AddQueueItem` binds queue + folder — both externalised for deployment. |

### 12.3 Constraints

| ID | Constraint |
|---|---|
| C-1 | Unattended only. No user interaction, no UI automation, no persistence — the job cannot be suspended mid-record. |
| C-2 | Configuration is per-folder. Simulating two different business processes concurrently requires two Orchestrator folders (or two asset sets), since the asset names are hard-coded. |
| C-3 | The injected failure probability, retry ceiling, delay bounds, queue deadline (+2 days), and priority are code constants — changing them is a code change and a redeploy. |
| C-4 | The queue name is derived from the automation name (BR-2), so renaming the automation renames the queue. |

### 12.4 Risks and observations from the code

| ID | Observation | Impact |
|---|---|---|
| R-1 | `GetAgentData` and `GetTransaction` take a **reference** to `Configuration.StandardLogFields` and `Add` to it rather than copying. A second call in the same job would throw a duplicate-key `ArgumentException`. Both are currently called at most once per job on the paths that add keys, so the defect is latent. `UtilityHelpers.GetAdditionalLogFields` — which copies correctly — is the intended pattern. | Latent failure if either workflow is reused within a run. |
| R-2 | BR-4's retry guard (`attemptNumber > 3` before increment) yields 4 attempts while the adjacent `maxRetries` variable reads 3, and the logged attempt number is post-increment. | Retry counts in logs and reporting read one higher than intended. |
| R-3 | `mock_data_records` is injected at the top level of the configuration JSON, but the agent prompt reads "unless the JSON itself specifies a valid record count" without naming that key. | Requested record count may be silently ignored; the agent falls back to 10–20. |
| R-4 | Lenient number/datetime coercion (BR-7) hides data-map errors as `0` / `0001-01-01` values. | Silent data-quality loss in Insights. |
| R-5 | `ep_Performer` never populates `StandardLogFields`, and both `ep_Performer` and `ep_Dispatcher` hold fields that are only partly used. Performer-path logs therefore carry fewer standard fields than single-job logs. | Inconsistent log enrichment between execution models. |
| R-6 | Several `catch` blocks catch and immediately rethrow with no added behaviour (`Configuration`, `LoggableInsightsData`, `Process`, `ep_SingleJob`). | Dead code; no functional impact. |
| R-7 | `output_schema` and `business_process_specific_kpis` are parsed but unused (§5.2). | Configuration promises more simulation fidelity than is delivered. |
| R-8 | `LogInsightsData` retains a large commented-out earlier implementation (`LogCustomVariableFields`). | Maintenance noise. |
| R-9 | Two user-visible log strings are misspelled: `Recieved stop request from Orchestator.` and `will be processedd.`. | Cosmetic; affects log searches. |

---

## 13. Traceability — document section to source file

| PDD section | Source |
|---|---|
| §1, §5, §12.2 | `project.json`, `project.uiproj`, `entry-points.json`, `README.md`, `.project/PackageBindingsMetadata.json` |
| §3.2, §4.3 | `ep_SingleJob.cs` |
| §3.2, §4.4.1 | `ep_Dispatcher.cs` |
| §3.2, §4.4.2 | `ep_Performer.cs` |
| §4.1, §7.1 | `Workflows/GetConfiguration.cs`, `Models/Configuration.cs`, `Models/InsightsDataMap.cs` |
| §4.2, §6.1 | `Workflows/GetAgentData.cs`, `Models/AgentData.cs`, `agents/Simulacrum Data Agent Solution/Simulacrum Data Agent/agent.json` |
| §4.4.2, BR-9, BR-10 | `Workflows/GetTransaction.cs`, `Workflows/ShouldStop.xaml` |
| §4.5, BR-5, BR-11 | `Workflows/Process.cs`, `Models/LoggableInsightsData.cs` |
| §4.6, BR-6 | `Workflows/LogInsightsData.cs` |
| §4.7, §10 | `Workflows/GlobalException.cs` |
| §7.3 | `Common/UtilityHelpers.cs`, `Workflows/LogInsightsData.cs`, `Workflows/Process.cs` |
| §7.2 | `skills/automation-hub-ideas/references/v2-data-documentation-schema.json` |

---

## 14. Open items for SME review

| # | Item |
|---|---|
| 1 | Is the omission of output-record simulation (§5.2) intentional, or is `output_schema` meant to drive a simulated write-back? |
| 2 | Should `business_process_specific_kpis` drive simulated KPI emission? |
| 3 | What is the intended failure rate for demonstrations? 0.1 % per step (BR-5) means most demo runs show no exceptions at all. |
| 4 | Should the failure probability, retry ceiling, and delay bounds move into the configuration asset (C-3)? |
| 5 | Confirm the intended retry count for the single-job model — 3 or 4 attempts (R-2). |
| 6 | Target record volumes and run durations per demo scenario (§9). |
| 7 | Should the queue name be configurable rather than derived from the automation name (BR-2 / C-4)? |
