<#
.SYNOPSIS
    Creates the Northwind desktop wallpaper (with the service desk number) in the NETLOGON share.

.DESCRIPTION
    Used by GPO U_Desktop_Wallpaper. Users see on their desktop whom to call and what to have ready.
    Text starts at x=340 so it survives the "Fill" style on 4:3 screens, which crops the sides of a
    16:9 image (found in the lab: the first version was cut off on the left).
    Run on the DC as a domain admin. Windows PowerShell 5.1.

.EXAMPLE
    .\New-NorthwindWallpaper.ps1
    .\New-NorthwindWallpaper.ps1 -Extension '-200' -Mail 'it@example.com'
#>
[CmdletBinding()]
param(
    [string]$Company   = 'Northwind Handel GmbH',
    [string]$Extension = '-100',
    [string]$Mail      = 'servicedesk@northwind-handel.de',
    [string]$Path      = "C:\Windows\SYSVOL\sysvol\$((Get-CimInstance Win32_ComputerSystem).Domain)\scripts\northwind-wallpaper.jpg"
)

Add-Type -AssemblyName System.Drawing
$bmp = New-Object System.Drawing.Bitmap 1920, 1080
$g = [System.Drawing.Graphics]::FromImage($bmp)
try {
    $g.SmoothingMode = 'AntiAlias'; $g.TextRenderingHint = 'AntiAlias'
    $g.Clear([System.Drawing.Color]::FromArgb(11, 31, 58))
    $white = [System.Drawing.Brushes]::White
    $blue  = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(95, 179, 255))
    # [single] + FontStyle: 'Bold' as a string matches several Font constructors (found in the lab)
    $big   = New-Object System.Drawing.Font('Segoe UI', [single]48, [System.Drawing.FontStyle]::Bold)
    $mid   = New-Object System.Drawing.Font('Segoe UI', [single]22)
    $small = New-Object System.Drawing.Font('Segoe UI', [single]18)
    $g.DrawString($Company, $big, $white, 340, 720)
    $g.DrawString("IT-Service-Desk:  Durchwahl $Extension", $mid, $blue, 344, 810)
    $g.DrawString($Mail, $mid, $blue, 344, 855)
    $g.DrawString('PC-Name und Fehlermeldung bereithalten.', $small, $white, 344, 910)
    $bmp.Save($Path, [System.Drawing.Imaging.ImageFormat]::Jpeg)
} finally {
    $g.Dispose(); $bmp.Dispose()
}
Get-Item $Path | Select-Object FullName, Length
