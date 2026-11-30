#Requires -RunAsAdministrator
#Requires -Modules ActiveDirectory
<#
.SYNOPSIS
    Creates the Northwind OU tree, AGDLP groups and file shares with NTFS permissions.

.DESCRIPTION
    Idempotent: existing OUs, groups, folders and shares are left as they are.
    Run on NW-DC01 as Domain Admin. Use -WhatIf to preview.

.EXAMPLE
    .\Build-ADStructure.ps1 -WhatIf
    .\Build-ADStructure.ps1 -ShareRoot D:\Shares
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [string]$ShareRoot = 'C:\Shares'
)

$ErrorActionPreference = 'Stop'
Import-Module ActiveDirectory

$domain   = Get-ADDomain
$domainDN = $domain.DistinguishedName
$netbios  = $domain.NetBIOSName
$rootDN   = "OU=Northwind,$domainDN"

$departments = 'Management', 'Sales', 'Accounting', 'Warehouse', 'IT'

# --- 1. OUs ------------------------------------------------------------------
$ous = @(
    @{ Name = 'Northwind';       Path = $domainDN }
    @{ Name = 'Users';           Path = $rootDN }
    @{ Name = 'Computers';       Path = $rootDN }
    @{ Name = 'Workstations';    Path = "OU=Computers,$rootDN" }
    @{ Name = 'Laptops';         Path = "OU=Computers,$rootDN" }
    @{ Name = 'Servers';         Path = $rootDN }
    @{ Name = 'Groups';          Path = $rootDN }
    @{ Name = 'Global';          Path = "OU=Groups,$rootDN" }
    @{ Name = 'DomainLocal';     Path = "OU=Groups,$rootDN" }
    @{ Name = 'ServiceAccounts'; Path = $rootDN }
    @{ Name = 'Disabled';        Path = $rootDN }
)
$ous += $departments | ForEach-Object { @{ Name = $_; Path = "OU=Users,$rootDN" } }

foreach ($ou in $ous) {
    $dn = "OU=$($ou.Name),$($ou.Path)"
    if (Get-ADOrganizationalUnit -Filter "DistinguishedName -eq '$dn'" -ErrorAction SilentlyContinue) {
        Write-Verbose "OU exists: $dn"; continue
    }
    if ($PSCmdlet.ShouldProcess($dn, 'Create OU')) {
        New-ADOrganizationalUnit -Name $ou.Name -Path $ou.Path -ProtectedFromAccidentalDeletion $true
        Write-Host "[+] OU $dn" -ForegroundColor Green
    }
}

# --- 2. Groups ---------------------------------------------------------------
function New-LabGroup {
    param([string]$Name, [ValidateSet('Global', 'DomainLocal')][string]$Scope, [string]$Description)
    $path = "OU=$Scope,OU=Groups,$rootDN"
    if (Get-ADGroup -Filter "Name -eq '$Name'" -ErrorAction SilentlyContinue) { Write-Verbose "Group exists: $Name"; return }
    if ($PSCmdlet.ShouldProcess($Name, "Create $Scope security group")) {
        New-ADGroup -Name $Name -SamAccountName $Name -GroupScope $Scope -GroupCategory Security `
                    -Path $path -Description $Description
        Write-Host "[+] Group $Name ($Scope)" -ForegroundColor Green
    }
}

foreach ($dept in $departments) { New-LabGroup -Name "GG_$dept" -Scope Global -Description "All $dept staff" }
New-LabGroup -Name 'GG_AllStaff'    -Scope Global -Description 'All employees (contains department groups)'
New-LabGroup -Name 'GG_IT_Admins'   -Scope Global -Description 'IT administrators (local admin on clients)'
New-LabGroup -Name 'GG_Sales_Leads' -Scope Global -Description 'Sales team leads (delegated password reset)'

# Share definitions: name -> who gets Modify / Read (global groups)
$shares = @(
    @{ Name = 'Sales';      Modify = @('GG_Sales');      Read = @('GG_Management') }
    @{ Name = 'Accounting'; Modify = @('GG_Accounting'); Read = @('GG_Management') }
    @{ Name = 'Warehouse';  Modify = @('GG_Warehouse');  Read = @('GG_Sales') }
    @{ Name = 'Public';     Modify = @('GG_AllStaff');   Read = @() }
)

foreach ($s in $shares) {
    New-LabGroup -Name "DL_FS_$($s.Name)_M" -Scope DomainLocal -Description "Modify on \\$env:COMPUTERNAME\$($s.Name)"
    if ($s.Read) { New-LabGroup -Name "DL_FS_$($s.Name)_R" -Scope DomainLocal -Description "Read on \\$env:COMPUTERNAME\$($s.Name)" }
}

# --- 3. Nesting (G -> DL) ----------------------------------------------------
function Add-Nesting([string]$Group, [string[]]$Members) {
    if (-not $Members) { return }
    if (-not (Get-ADGroup -Filter "Name -eq '$Group'" -ErrorAction SilentlyContinue)) { return }  # -WhatIf run
    $current = Get-ADGroupMember $Group | Select-Object -ExpandProperty SamAccountName
    $toAdd   = $Members | Where-Object { $_ -notin $current }
    if ($toAdd -and $PSCmdlet.ShouldProcess($Group, "Add members $($toAdd -join ', ')")) {
        Add-ADGroupMember -Identity $Group -Members $toAdd
        Write-Host "[+] $($toAdd -join ', ') -> $Group" -ForegroundColor Green
    }
}

Add-Nesting -Group 'GG_AllStaff' -Members ($departments | ForEach-Object { "GG_$_" })
foreach ($s in $shares) {
    Add-Nesting -Group "DL_FS_$($s.Name)_M" -Members $s.Modify
    if ($s.Read) { Add-Nesting -Group "DL_FS_$($s.Name)_R" -Members $s.Read }
}

# --- 4. Folders, NTFS and SMB shares ----------------------------------------
foreach ($s in $shares) {
    $path = Join-Path $ShareRoot $s.Name

    if (-not (Test-Path $path) -and $PSCmdlet.ShouldProcess($path, 'Create folder')) {
        New-Item -Path $path -ItemType Directory -Force | Out-Null
    }

    if ($PSCmdlet.ShouldProcess($path, 'Set NTFS ACL (inheritance off, DL groups only)')) {
        $grants = @(
            '*S-1-5-18:(OI)(CI)F',          # SYSTEM
            '*S-1-5-32-544:(OI)(CI)F',      # BUILTIN\Administrators
            "$netbios\DL_FS_$($s.Name)_M:(OI)(CI)M"
        )
        if ($s.Read) { $grants += "$netbios\DL_FS_$($s.Name)_R:(OI)(CI)RX" }
        & icacls.exe $path /inheritance:r /grant:r $grants | Out-Null
        if ($LASTEXITCODE -ne 0) { throw "icacls failed on $path" }
        Write-Host "[+] NTFS set on $path" -ForegroundColor Green
    }

    if (-not (Get-SmbShare -Name $s.Name -ErrorAction SilentlyContinue) -and
        $PSCmdlet.ShouldProcess("\\$env:COMPUTERNAME\$($s.Name)", 'Create SMB share with access-based enumeration')) {
        New-SmbShare -Name $s.Name -Path $path `
                     -FullAccess 'BUILTIN\Administrators' `
                     -ChangeAccess 'NT AUTHORITY\Authenticated Users' `
                     -FolderEnumerationMode AccessBased | Out-Null
        Write-Host "[+] Share \\$env:COMPUTERNAME\$($s.Name)" -ForegroundColor Green
    }
}

# --- 5. New computers/users land in the right OU ---------------------------
if ($PSCmdlet.ShouldProcess('Default containers', 'Redirect computers/users to Northwind OUs')) {
    & redircmp.exe "OU=Workstations,OU=Computers,$rootDN" | Out-Null
    & redirusr.exe "OU=Users,$rootDN" | Out-Null
}

Write-Host "`nDone. Next: create users with project 03, then run New-LabGPOs.ps1" -ForegroundColor Cyan
