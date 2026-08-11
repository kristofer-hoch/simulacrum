# Automation Hub API Notes

Use these notes when a task requires live Automation Hub discovery or writes and the `uip` CLI does not expose the required operation.

## API-Only Creation Rule

Create Automation Hub ideas only through Automation Hub APIs. Do not use CSV import templates, browser UI form entry, RPA/UI automation, or simulated clicks as the creation path for this skill.

Import templates may be generated for offline review or stakeholder signoff, but they are not the mechanism of record for creating ideas. For live creation, discover the current tenant schema and call the appropriate Automation Hub process/idea API endpoints directly.

## Session

Start from `uip.cmd login refresh --output json`. The session provides:

- `BaseUrl`
- `OrganizationName`
- `TenantName`
- `AccessToken`

Exchange the cloud token for an Automation Hub token with:

`GET {BaseUrl}/{OrganizationName}/{TenantName}/automationhub_/api/v1/auth/fps-login`

Headers:

- `x-id-token: {cloud access token}`
- `Authorization: Bearer {cloud access token}`
- `Tenant: {OrganizationName}/{TenantName}/automationhub_`
- `authType: fps`
- `PUBLIC_URL: https://ah-prod-webclient-blue-us.uipath.com`
- `BUILD_VERSION: s197`

Use the returned Automation Hub token as `Authorization: Bearer {automation hub token}` for later calls.

## Discovery Endpoints

- Categories: `GET /api/v1/categories`
- Applications: `GET /api/v1/admin/applications?page=1&limit=1000`
- Automations: `GET /api/v1/processes?page={page}&limit={limit}`
- Search automations: `GET /api/v1/processes?s={search}&page=1&limit=30`
- View process: `GET /api/v1/co/process/view/{processId}`
- Save process: `POST /api/v1/co/process/{processId}` with the full process object

For creating ideas, inspect the current Automation Hub web client/API behavior for the tenant, then call the underlying API route directly with the same payload shape. Save the returned process ID/slug and re-read the process before enrichment.

## Category Shape

Categories are hierarchical:

- `category_id`
- `category_name`
- `category_level_id`
- `subcategories`

Validate category paths from the live hierarchy. Do not assume local CSV categories are current.

## Application Shape

Typical application fields include:

- `application_id`
- `application_name`
- `application_version`
- `application_language`
- `application_is_citrix_client`
- `categoryIds`

For idea-level assignment, fetch the full process, set `process.applications` to the selected existing application objects or minimal new application objects, save the process, then re-read the process to verify `applications` and `process_num_applications`.

## Automation ID Detection

Current automations may expose IDs in different fields depending on the view and assessment configuration. Check, in order:

1. `ovr-overview_auto_generated_id`
2. `automation_id`
3. `process_automation_id`
4. display variants ending in `__display`
5. assessment answers if the task specifically needs deep ID recovery

Always build a normalized uniqueness set before proposing or writing new IDs.
