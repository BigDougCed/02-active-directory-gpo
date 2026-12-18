#Requires -RunAsAdministrator
#Requires -Modules GroupPolicy, ActiveDirectory
<#
.SYNOPSIS
    Creates and links the Northwind GPOs and sets their registry-based settings.

.DESCRIPTION
    Settings that are not plain registry values (Drive Maps preferences, Restricted Groups,
    logon banner, firewall, security filtering with Deny) are configured afterwards in GPMC.
    See docs/gpo-catalog.md.

.EXAMPLE
    .\New-LabGPOs.ps1 -WhatIf
    .\New-LabGPOs.ps1
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [string]$IntranetUrl = 'https://intranet.northwind.internal'
)

$ErrorActionPreference = 'Stop'
$domainDN = (Get-ADDomain).DistinguishedName
$rootDN   = "OU=Northwind,$domainDN"

$gpos = @(
    @{ Name = 'C_Security_Baseline';      Target = "OU=Computers,$rootDN";                 Half = 'UserSettingsDisabled' }
    @{ Name = 'C_Screen_Lock';            Target = "OU=Computers,$rootDN";                 Half = 'UserSettingsDisabled' }
    @{ Name = 'C_USB_Storage_Block';      Target = "OU=Workstations,OU=Computers,$rootDN"; Half = 'UserSettingsDisabled' }
    @{ Name = 'C_Local_Admins';           Target = "OU=Computers,$rootDN";                 Half = 'UserSettingsDisabled' }
    @{ Name = 'U_Drive_Mappings';         Target = "OU=Users,$rootDN";                     Half = 'ComputerSettingsDisabled' }
    @{ Name = 'U_Desktop_Wallpaper';      Target = "OU=Users,$rootDN";                     Half = 'ComputerSettingsDisabled' }
    @{ Name = 'U_Control_Panel_Restrict'; Target = "OU=Users,$rootDN";                     Half = 'ComputerSettingsDisabled' }
)

# Registry-based settings: GPO name -> list of values
$registrySettings = @{
    'C_Security_Baseline' = @(
        @{ Key = 'HKLM\Software\Policies\Microsoft\Windows NT\DNSClient'; Value = 'EnableMulticast'; Type = 'DWord'; Data = 0 }
    )
    'C_Screen_Lock' = @(
        @{ Key = 'HKLM\Software\Microsoft\Windows\CurrentVersion\Policies\System'; Value = 'InactivityTimeoutSecs'; Type = 'DWord'; Data = 600 }
    )
    'C_USB_Storage_Block' = @(
        @{ Key = 'HKLM\Software\Policies\Microsoft\Windows\RemovableStorageDevices'; Value = 'Deny_All'; Type = 'DWord'; Data = 1 }
    )
    'U_Desktop_Wallpaper' = @(
        @{ Key = 'HKCU\Software\Policies\Microsoft\Edge'; Value = 'HomepageLocation'; Type = 'String'; Data = $IntranetUrl }
        @{ Key = 'HKCU\Software\Policies\Microsoft\Edge'; Value = 'ShowHomeButton';   Type = 'DWord';  Data = 1 }
    )
    'U_Control_Panel_Restrict' = @(
        @{ Key = 'HKCU\Software\Microsoft\Windows\CurrentVersion\Policies\Explorer'; Value = 'NoControlPanel'; Type = 'DWord'; Data = 1 }
    )
}

foreach ($g in $gpos) {
    $gpo = Get-GPO -Name $g.Name -ErrorAction SilentlyContinue
    if (-not $gpo) {
        if (-not $PSCmdlet.ShouldProcess($g.Name, 'Create GPO')) { continue }
        $gpo = New-GPO -Name $g.Name -Comment 'Northwind lab - see docs/gpo-catalog.md'
        Write-Host "[+] GPO $($g.Name)" -ForegroundColor Green
    }

    # Disable the unused half of the GPO for faster processing
    if ($gpo.GpoStatus -ne $g.Half -and $PSCmdlet.ShouldProcess($g.Name, "Set status $($g.Half)")) {
        $gpo.GpoStatus = $g.Half
    }

    $linked = (Get-GPInheritance -Target $g.Target).GpoLinks | Where-Object DisplayName -eq $g.Name
    if (-not $linked -and $PSCmdlet.ShouldProcess($g.Target, "Link $($g.Name)")) {
        New-GPLink -Name $g.Name -Target $g.Target -LinkEnabled Yes | Out-Null
        Write-Host "    linked to $($g.Target)"
    }

    foreach ($r in $registrySettings[$g.Name]) {
        if ($PSCmdlet.ShouldProcess($g.Name, "Set $($r.Key)\$($r.Value) = $($r.Data)")) {
            Set-GPRegistryValue -Name $g.Name -Key $r.Key -ValueName $r.Value -Type $r.Type -Value $r.Data | Out-Null
            Write-Host "    $($r.Value) = $($r.Data)"
        }
    }
}

# --- Password & lockout policy (Default Domain Policy) ----------------------
if ($PSCmdlet.ShouldProcess((Get-ADDomain).DNSRoot, 'Set default domain password and lockout policy')) {
    Set-ADDefaultDomainPasswordPolicy -Identity (Get-ADDomain).DNSRoot `
        -MinPasswordLength 12 -ComplexityEnabled $true `
        -MaxPasswordAge (New-TimeSpan -Days 365) -PasswordHistoryCount 12 `
        -LockoutThreshold 5 -LockoutDuration (New-TimeSpan -Minutes 15) `
        -LockoutObservationWindow (New-TimeSpan -Minutes 15)
    Write-Host '[+] Default domain password policy updated' -ForegroundColor Green
}

Write-Host "`nNext manual steps in GPMC: Drive Maps (U_Drive_Mappings), Local group preference for Administrators (C_Local_Admins)," -ForegroundColor Cyan
Write-Host 'logon banner + firewall (C_Security_Baseline), Deny "Apply group policy" for GG_IT_Admins on' -ForegroundColor Cyan
Write-Host 'U_Control_Panel_Restrict (user policy). IT exemption for C_USB_Storage_Block: separate OU or computer group.' -ForegroundColor Cyan
Write-Host 'Then run: gpupdate /force on NW-WS-001.' -ForegroundColor Cyan
