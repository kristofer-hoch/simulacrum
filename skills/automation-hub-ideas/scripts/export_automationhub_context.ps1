param(
    [string]$ExpectedOrganization = "",
    [string]$ExpectedTenant = "",
    [string]$OutputDirectory = ".",
    [int]$PageSize = 100
)

$ErrorActionPreference = "Stop"
. "$PSScriptRoot\automationhub_common.ps1"

if (-not (Test-Path -LiteralPath $OutputDirectory)) {
    New-Item -ItemType Directory -Path $OutputDirectory | Out-Null
}

$ah = Get-AutomationHubSession -ExpectedOrganization $ExpectedOrganization -ExpectedTenant $ExpectedTenant
$categories = Invoke-AutomationHubApi -AhSession $ah -Path "/api/v1/categories" -Method GET
$applications = Invoke-AutomationHubApi -AhSession $ah -Path "/api/v1/admin/applications?page=1&limit=1000" -Method GET

$automations = @()
$page = 1
do {
    $response = Invoke-AutomationHubApi -AhSession $ah -Path "/api/v1/processes?page=$page&limit=$PageSize" -Method GET
    $items = @($response.data.processes)
    $automations += $items
    $totalPages = [int]($response.data.totalPages)
    if ($totalPages -le 0) { $totalPages = $page }
    $page++
} while ($page -le $totalPages)

$automationIds = @()
foreach ($automation in $automations) {
    foreach ($candidate in (Get-AutomationIdCandidates -Automation $automation)) {
        $automationIds += [pscustomobject]@{
            automation_id = $candidate
            normalized = $candidate.ToUpperInvariant()
            process_id = $automation.process_id
            process_name = $automation.process_name
        }
    }
}

$context = [pscustomobject]@{
    exported_at = (Get-Date).ToUniversalTime().ToString("o")
    organization = $ah.Organization
    tenant = $ah.Tenant
    user_email = $ah.UserEmail
    categories = $categories.data
    applications = $applications.data.applications
    automations = $automations
    automation_ids = @($automationIds | Sort-Object normalized -Unique)
}

$path = Join-Path $OutputDirectory "automation-hub-context.json"
$context | ConvertTo-Json -Depth 100 | Set-Content -LiteralPath $path -Encoding UTF8

[pscustomobject]@{
    organization = $ah.Organization
    tenant = $ah.Tenant
    category_count = @($categories.data.categories).Count
    application_count = @($applications.data.applications).Count
    automation_count = @($automations).Count
    automation_id_count = @($context.automation_ids).Count
    output = $path
} | ConvertTo-Json -Depth 6
