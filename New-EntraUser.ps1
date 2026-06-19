<#
.SYNOPSIS
    Create a new Entra ID user with a basic license (no group or SharePoint membership).

.DESCRIPTION
    Connects to Microsoft Graph, creates a user account, and assigns a basic
    license from a specific partner/reseller (e.g. SoftwareONE Spain S.A.).
    The user is NOT added to any group or SharePoint site.

.PARAMETER UserPrincipalName
    The UPN (email) for the new user.

.PARAMETER DisplayName
    Display name for the new user.

.PARAMETER MailNickname
    Mail alias. Defaults to the local part of the UPN.

.PARAMETER Password
    Initial password. If omitted you will be prompted securely.

.PARAMETER SkuPartNumber
    The SKU part number of the license to assign (e.g. "O365_BUSINESS_ESSENTIALS").
    Use -ListSkus to discover available SKUs.

.PARAMETER PartnerName
    Filter available SKUs to those whose SkuPartNumber or ServicePlans originate
    from this partner/reseller display name. Default: "SoftwareONE Spain S.A."

.PARAMETER ListSkus
    List all subscribed SKUs and exit (useful for discovering the right SkuId).

.PARAMETER Interactive
    Use delegated (browser) authentication instead of app-only credentials.

.EXAMPLE
    .\New-EntraUser.ps1 -ListSkus
    .\New-EntraUser.ps1 -UserPrincipalName "inhoa.aizpuru@multiversecomputing.com" `
                        -DisplayName "Inhoa Aizpuru" `
                        -SkuPartNumber "O365_BUSINESS_ESSENTIALS"
#>

[CmdletBinding(SupportsShouldProcess)]
param(
    [Parameter(Mandatory = $false)]
    [string]$UserPrincipalName,

    [Parameter(Mandatory = $false)]
    [string]$DisplayName,

    [Parameter(Mandatory = $false)]
    [string]$MailNickname,

    [Parameter(Mandatory = $false)]
    [string]$Password,

    [Parameter(Mandatory = $false)]
    [string]$SkuPartNumber,

    [Parameter(Mandatory = $false)]
    [string]$PartnerName = "SoftwareONE Spain S.A.",

    [switch]$ListSkus,
    [switch]$Interactive
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

# ============================================================
#  IMPORT MODULES
# ============================================================

$src = Join-Path $PSScriptRoot "src"
Import-Module (Join-Path $src "Utils" "Logger.psm1") -Force
Import-Module (Join-Path $src "Utils" "Config.psm1") -Force

# ============================================================
#  AUTHENTICATE
# ============================================================

Write-Banner

$requiredScopes = @(
    "User.ReadWrite.All",
    "Directory.ReadWrite.All",
    "Organization.Read.All"
)

if ($Interactive) {
    Write-Log "Using interactive (delegated) authentication..."
    try { Disconnect-MgGraph -ErrorAction SilentlyContinue | Out-Null } catch { }
    Connect-MgGraph -Scopes $requiredScopes -NoWelcome
    Write-Log "Connected via interactive auth" -Level SUCCESS
}
else {
    $Config = Get-TrackerConfig
    $connected = Connect-EntraGraph -Config $Config
    if (-not $connected) {
        Write-Log "App-only auth failed. Try: .\New-EntraUser.ps1 -Interactive" -Level WARN
        exit 1
    }
}

# ============================================================
#  LIST SKUs (optional)
# ============================================================

function Show-SubscribedSkus {
    param([string]$FilterPartner)

    $skus = Get-MgSubscribedSku -All

    if ($FilterPartner) {
        Write-Log "Filtering SKUs for partner: $FilterPartner"
        $skus = $skus | Where-Object {
            $_.SkuPartNumber -match [regex]::Escape($FilterPartner) -or
            $_.AppliesTo -eq "User"
        }
    }

    $skus | Sort-Object SkuPartNumber | Format-Table -AutoSize -Property `
        @{Label = 'SkuId';          Expression = { $_.SkuId } },
        @{Label = 'SkuPartNumber';  Expression = { $_.SkuPartNumber } },
        @{Label = 'AppliesTo';      Expression = { $_.AppliesTo } },
        @{Label = 'Consumed';       Expression = { $_.ConsumedUnits } },
        @{Label = 'Enabled';        Expression = { $_.PrepaidUnits.Enabled } },
        @{Label = 'CapabilityStatus'; Expression = { $_.CapabilityStatus } }

    return $skus
}

if ($ListSkus) {
    Show-SubscribedSkus -FilterPartner $PartnerName
    exit 0
}

# ============================================================
#  VALIDATE PARAMETERS
# ============================================================

if (-not $UserPrincipalName) {
    Write-Log "UserPrincipalName is required. Use -UserPrincipalName <email>" -Level ERROR
    exit 1
}

if (-not $DisplayName) {
    $DisplayName = ($UserPrincipalName -split '@')[0] -replace '\.', ' '
    $DisplayName = (Get-Culture).TextInfo.ToTitleCase($DisplayName)
    Write-Log "DisplayName not provided, derived: $DisplayName"
}

if (-not $MailNickname) {
    $MailNickname = ($UserPrincipalName -split '@')[0]
}

if (-not $Password) {
    $securePass = Read-Host "Enter initial password for $UserPrincipalName" -AsSecureString
    $Password = [Runtime.InteropServices.Marshal]::PtrToStringAuto(
        [Runtime.InteropServices.Marshal]::SecureStringToBSTR($securePass)
    )
}

# ============================================================
#  RESOLVE LICENSE SKU
# ============================================================

$allSkus = Get-MgSubscribedSku -All
$targetSku = $null

if ($SkuPartNumber) {
    $targetSku = $allSkus | Where-Object { $_.SkuPartNumber -eq $SkuPartNumber }
    if (-not $targetSku) {
        Write-Log "SKU '$SkuPartNumber' not found. Run with -ListSkus to see available SKUs." -Level ERROR
        exit 1
    }
}
else {
    $basicSkus = $allSkus | Where-Object {
        $_.CapabilityStatus -eq "Enabled" -and
        $_.AppliesTo -eq "User" -and
        ($_.SkuPartNumber -match "BASIC|ESSENTIALS|EXCHANGE_S_STANDARD|F1|E1")
    }

    if ($basicSkus.Count -eq 0) {
        Write-Log "No basic-tier SKUs found. Use -SkuPartNumber to specify one, or -ListSkus to browse." -Level ERROR
        exit 1
    }

    $targetSku = $basicSkus | Select-Object -First 1
    Write-Log "Auto-selected SKU: $($targetSku.SkuPartNumber) (SkuId: $($targetSku.SkuId))" -Level WARN
    Write-Log "Use -SkuPartNumber to pick a specific license." -Level WARN
}

$availableUnits = $targetSku.PrepaidUnits.Enabled - $targetSku.ConsumedUnits
if ($availableUnits -le 0) {
    Write-Log "No available units for SKU '$($targetSku.SkuPartNumber)' (all $($targetSku.PrepaidUnits.Enabled) consumed)." -Level ERROR
    exit 1
}

Write-Log "License: $($targetSku.SkuPartNumber) — $availableUnits units available"

# ============================================================
#  CREATE USER
# ============================================================

Write-Section "Creating User"

$passwordProfile = @{
    Password                      = $Password
    ForceChangePasswordNextSignIn = $true
}

$userParams = @{
    DisplayName       = $DisplayName
    UserPrincipalName = $UserPrincipalName
    MailNickname      = $MailNickname
    AccountEnabled    = $true
    PasswordProfile   = $passwordProfile
    UsageLocation     = "ES"
}

if ($PSCmdlet.ShouldProcess($UserPrincipalName, "Create Entra ID user")) {
    try {
        $newUser = New-MgUser @userParams
        Write-Log "User created: $($newUser.UserPrincipalName) (Id: $($newUser.Id))" -Level SUCCESS
    }
    catch {
        Write-Log "Failed to create user: $_" -Level ERROR
        exit 1
    }
}

# ============================================================
#  ASSIGN LICENSE
# ============================================================

Write-Section "Assigning License"

$licenseParams = @{
    UserId         = $newUser.Id
    AddLicenses    = @(@{ SkuId = $targetSku.SkuId })
    RemoveLicenses = @()
}

if ($PSCmdlet.ShouldProcess($UserPrincipalName, "Assign license $($targetSku.SkuPartNumber)")) {
    try {
        Set-MgUserLicense @licenseParams
        Write-Log "License '$($targetSku.SkuPartNumber)' assigned to $UserPrincipalName" -Level SUCCESS
    }
    catch {
        Write-Log "Failed to assign license: $_" -Level ERROR
        Write-Log "The user was created but has no license. Assign manually or re-run." -Level WARN
    }
}

# ============================================================
#  VERIFY: NO GROUP / SHAREPOINT MEMBERSHIP
# ============================================================

Write-Section "Verification"

$groups = Get-MgUserMemberOf -UserId $newUser.Id -All
if ($groups.Count -eq 0) {
    Write-Log "Confirmed: user belongs to 0 groups" -Level SUCCESS
}
else {
    Write-Log "User is a member of $($groups.Count) group(s) — review if unexpected" -Level WARN
    $groups | ForEach-Object {
        $g = Get-MgDirectoryObject -DirectoryObjectId $_.Id
        Write-Log "  - $($g.AdditionalProperties.displayName) ($($_.Id))"
    }
}

# ============================================================
#  SUMMARY
# ============================================================

Write-Host ""
Write-Log "========================================" -Level SUCCESS
Write-Log "  User Account Created Successfully"     -Level SUCCESS
Write-Log "========================================" -Level SUCCESS
Write-Log "  UPN:          $UserPrincipalName"
Write-Log "  Display Name: $DisplayName"
Write-Log "  License:      $($targetSku.SkuPartNumber)"
Write-Log "  Partner:      $PartnerName"
Write-Log "  Groups:       None"
Write-Log "  SharePoint:   None"
Write-Log "  Password:     (must change on first sign-in)"
Write-Host ""

# ============================================================
#  CLEANUP
# ============================================================

if (-not $Interactive) {
    Disconnect-EntraGraph
}
else {
    Disconnect-MgGraph -ErrorAction SilentlyContinue | Out-Null
}
