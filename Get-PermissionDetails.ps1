$ctx = Get-MgContext -ErrorAction SilentlyContinue
if (-not $ctx) {
    Connect-MgGraph -Scopes "Application.Read.All" -NoWelcome
}

# Get Microsoft Graph service principal (appId is constant across all tenants)
$graphSp = Get-MgServicePrincipal -Filter "appId eq '00000003-0000-0000-c000-000000000000'"

$perms = @('Files.Read.All', 'User.Read')
foreach ($name in $perms) {
    $scope = $graphSp.Oauth2PermissionScopes | Where-Object { $_.Value -eq $name }
    if ($scope) {
        Write-Host ""
        Write-Host "Permission : $($scope.Value)" -ForegroundColor Cyan
        Write-Host "Type       : Delegated (acts on behalf of signed-in user)"
        Write-Host "Consent    : $($scope.Type)"
        Write-Host "User Desc  : $($scope.UserConsentDescription)"
        Write-Host "Admin Desc : $($scope.AdminConsentDescription)"
    }
}
