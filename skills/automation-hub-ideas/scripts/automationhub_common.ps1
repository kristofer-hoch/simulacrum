function Get-UiPathLoginSession {
    param(
        [string]$ExpectedOrganization = "",
        [string]$ExpectedTenant = ""
    )

    $session = (uip.cmd login refresh --output json | ConvertFrom-Json).Data
    if (-not $session) {
        throw "Could not read UiPath login session. Run uip.cmd login first."
    }

    if ($ExpectedOrganization -and $session.OrganizationName -ne $ExpectedOrganization) {
        throw "Active UiPath organization '$($session.OrganizationName)' does not match expected '$ExpectedOrganization'."
    }
    if ($ExpectedTenant -and $session.TenantName -ne $ExpectedTenant) {
        throw "Active UiPath tenant '$($session.TenantName)' does not match expected '$ExpectedTenant'."
    }

    return $session
}

function Get-AutomationHubSession {
    param(
        [string]$ExpectedOrganization = "",
        [string]$ExpectedTenant = ""
    )

    $session = Get-UiPathLoginSession -ExpectedOrganization $ExpectedOrganization -ExpectedTenant $ExpectedTenant
    $base = $session.BaseUrl.TrimEnd("/")
    $org = $session.OrganizationName
    $tenant = $session.TenantName
    $cloudToken = $session.AccessToken
    $ahRoot = "$base/$org/$tenant/automationhub_"

    $loginHeaders = @{
        Accept = "application/json, text/plain, */*"
        "x-id-token" = $cloudToken
        Authorization = "Bearer $cloudToken"
        Tenant = "$org/$tenant/automationhub_"
        authType = "fps"
        PUBLIC_URL = "https://ah-prod-webclient-blue-us.uipath.com"
        BUILD_VERSION = "s197"
        "x-ah-system-lang" = "en-US"
        "x-ah-product-lang" = "en"
    }

    $login = Invoke-RestMethod -Uri "$ahRoot/api/v1/auth/fps-login" -Method Get -Headers $loginHeaders -TimeoutSec 30
    if (-not $login.data.token) {
        throw "Automation Hub login did not return a token."
    }

    $headers = @{
        Accept = "application/json, text/plain, */*"
        "x-connect-localization" = "en"
        PUBLIC_URL = "https://ah-prod-webclient-blue-us.uipath.com"
        BUILD_VERSION = "s197"
        "x-ah-referer" = "$ahRoot"
        "x-ah-user-cloud-access-token" = $cloudToken
        Authorization = "Bearer $($login.data.token)"
    }

    [pscustomobject]@{
        BaseUrl = $base
        Organization = $org
        Tenant = $tenant
        Root = $ahRoot
        ApiRoot = $ahRoot
        Headers = $headers
        UserEmail = $login.data.user.user_email
    }
}

function Invoke-AutomationHubApi {
    param(
        [Parameter(Mandatory)]$AhSession,
        [Parameter(Mandatory)][string]$Path,
        [ValidateSet("GET", "POST", "PATCH", "PUT", "DELETE")][string]$Method = "GET",
        $Body = $null
    )

    $uri = if ($Path.StartsWith("http")) { $Path } else { "$($AhSession.ApiRoot)$Path" }
    if ($null -ne $Body) {
        $json = $Body | ConvertTo-Json -Depth 100
        Invoke-RestMethod -Uri $uri -Method $Method -Headers $AhSession.Headers -Body $json -ContentType "application/json" -TimeoutSec 60
    } else {
        Invoke-RestMethod -Uri $uri -Method $Method -Headers $AhSession.Headers -TimeoutSec 60
    }
}

function Get-AutomationIdCandidates {
    param([Parameter(Mandatory)]$Automation)

    $fields = @(
        "ovr-overview_auto_generated_id",
        "ovr-overview_auto_generated_id__display",
        "automation_id",
        "automation_id__display",
        "process_automation_id",
        "process_automation_id__display"
    )

    foreach ($field in $fields) {
        if ($Automation.PSObject.Properties.Name -contains $field) {
            $value = [string]$Automation.$field
            if (-not [string]::IsNullOrWhiteSpace($value)) {
                $value.Trim()
            }
        }
    }
}
