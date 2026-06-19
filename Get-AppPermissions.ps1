param(
    [string]$AppId = "22ca0837-ca6a-427a-b44e-11698f130660"
)

# Connect to Microsoft Graph (reuses existing session if already connected)
$ctx = Get-MgContext -ErrorAction SilentlyContinue
if (-not $ctx) {
    Write-Host "Connecting to Microsoft Graph..." -ForegroundColor Yellow
    Connect-MgGraph -Scopes "Application.Read.All", "Directory.Read.All" -NoWelcome
}

# Try to find service principal by AppId first, then by Object ID
$sp = Get-MgServicePrincipal -Filter "appId eq '$AppId'" -ErrorAction SilentlyContinue
if (-not $sp) {
    $sp = Get-MgServicePrincipal -ServicePrincipalId $AppId -ErrorAction SilentlyContinue
}

if (-not $sp) {
    Write-Host "No service principal found for AppId '$AppId'."
    Write-Host "Trying as App Registration..."
    $app = Get-MgApplication -Filter "appId eq '$AppId'" -ErrorAction SilentlyContinue
    if (-not $app) {
        $app = Get-MgApplication -ApplicationId $AppId -ErrorAction SilentlyContinue
    }

    if ($app) {
        Write-Host ""
        Write-Host "=== App Registration ===" -ForegroundColor Cyan
        Write-Host "Name      : $($app.DisplayName)"
        Write-Host "Object ID : $($app.Id)"
        Write-Host "App ID    : $($app.AppId)"
        Write-Host ""
        Write-Host "=== Required Resource Access (configured permissions) ===" -ForegroundColor Cyan
        foreach ($rra in $app.RequiredResourceAccess) {
            $resourceSp = Get-MgServicePrincipal -Filter "appId eq '$($rra.ResourceAppId)'" -ErrorAction SilentlyContinue
            $resourceName = if ($resourceSp) { $resourceSp.DisplayName } else { $rra.ResourceAppId }
            Write-Host ""
            Write-Host "  Resource: $resourceName" -ForegroundColor Yellow
            foreach ($perm in $rra.ResourceAccess) {
                $type = if ($perm.Type -eq 'Role') { 'Application' } else { 'Delegated' }
                if ($perm.Type -eq 'Role') {
                    $permName = ($resourceSp.AppRoles | Where-Object { $_.Id -eq $perm.Id }).Value
                } else {
                    $permName = ($resourceSp.Oauth2PermissionScopes | Where-Object { $_.Id -eq $perm.Id }).Value
                }
                $displayName = if ($permName) { $permName } else { $perm.Id }
                Write-Host "    [$type] $displayName"
            }
        }
    } else {
        Write-Host "ERROR: No application or service principal found with ID '$AppId'." -ForegroundColor Red
    }
    exit
}

# Found a service principal
Write-Host ""
Write-Host "=== Service Principal ===" -ForegroundColor Cyan
Write-Host "Name      : $($sp.DisplayName)"
Write-Host "Object ID : $($sp.Id)"
Write-Host "App ID    : $($sp.AppId)"
Write-Host "Enabled   : $($sp.AccountEnabled)"
Write-Host ""

# --- Delegated permissions (OAuth2 permission grants) ---
Write-Host "=== Delegated Permission Grants (OAuth2) ===" -ForegroundColor Cyan
$grants = Get-MgServicePrincipalOauth2PermissionGrant -ServicePrincipalId $sp.Id -All -ErrorAction SilentlyContinue
if ($grants -and $grants.Count -gt 0) {
    foreach ($g in $grants) {
        $resourceSp = Get-MgServicePrincipal -ServicePrincipalId $g.ResourceId -ErrorAction SilentlyContinue
        $resourceName = if ($resourceSp) { $resourceSp.DisplayName } else { $g.ResourceId }
        Write-Host "  Resource    : $resourceName"
        Write-Host "  ConsentType : $($g.ConsentType)"
        Write-Host "  Scopes      : $($g.Scope)"
        Write-Host ""
    }
} else {
    Write-Host "  (none)" -ForegroundColor DarkGray
    Write-Host ""
}

# --- Application permissions (app role assignments granted TO this SP) ---
Write-Host "=== Application Permission Grants (App Roles assigned to this SP) ===" -ForegroundColor Cyan
$appRoleAssignments = Get-MgServicePrincipalAppRoleAssignment -ServicePrincipalId $sp.Id -All -ErrorAction SilentlyContinue
if ($appRoleAssignments -and $appRoleAssignments.Count -gt 0) {
    foreach ($r in $appRoleAssignments) {
        $resourceSp = Get-MgServicePrincipal -ServicePrincipalId $r.ResourceId -ErrorAction SilentlyContinue
        $roleName = ($resourceSp.AppRoles | Where-Object { $_.Id -eq $r.AppRoleId }).Value
        $resourceName = if ($resourceSp) { $resourceSp.DisplayName } else { $r.ResourceId }
        Write-Host "  Resource : $resourceName"
        Write-Host "  Role     : $(if ($roleName) { $roleName } else { $r.AppRoleId })"
        Write-Host ""
    }
} else {
    Write-Host "  (none)" -ForegroundColor DarkGray
    Write-Host ""
}

# --- Required resource access from the linked app registration ---
$linkedApp = Get-MgApplication -Filter "appId eq '$($sp.AppId)'" -ErrorAction SilentlyContinue
if ($linkedApp -and $linkedApp.RequiredResourceAccess) {
    Write-Host "=== Required Resource Access (App Registration manifest) ===" -ForegroundColor Cyan
    foreach ($rra in $linkedApp.RequiredResourceAccess) {
        $resourceSp2 = Get-MgServicePrincipal -Filter "appId eq '$($rra.ResourceAppId)'" -ErrorAction SilentlyContinue
        $resourceName = if ($resourceSp2) { $resourceSp2.DisplayName } else { $rra.ResourceAppId }
        Write-Host ""
        Write-Host "  Resource: $resourceName" -ForegroundColor Yellow
        foreach ($perm in $rra.ResourceAccess) {
            $type = if ($perm.Type -eq 'Role') { 'Application' } else { 'Delegated' }
            if ($perm.Type -eq 'Role') {
                $permName = ($resourceSp2.AppRoles | Where-Object { $_.Id -eq $perm.Id }).Value
            } else {
                $permName = ($resourceSp2.Oauth2PermissionScopes | Where-Object { $_.Id -eq $perm.Id }).Value
            }
            $displayName = if ($permName) { $permName } else { $perm.Id }
            Write-Host "    [$type] $displayName"
        }
    }
    Write-Host ""
}
