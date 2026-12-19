# Simple dependency-free tests for the decision logic.
# Run:  powershell -NoProfile -ExecutionPolicy Bypass -File tests\Test-Findings.ps1
. "$PSScriptRoot\..\advisor.ps1" -NoOpen -NoClipboard

$script:fail = 0
function Assert($name, $cond) {
    if ($cond) { Write-Host "  PASS  $name" -ForegroundColor Green }
    else { Write-Host "  FAIL  $name" -ForegroundColor Red; $script:fail++ }
}

function New-Facts {
    param([hashtable]$Override = @{})
    $base = [ordered]@{
        Model = 'Test Laptop X1'; OsName = 'Microsoft Windows 11 Home'; IsWindows10 = $false; UptimeDays = 1
        CpuName = 'Intel(R) Core(TM) i7-10750H'; CpuCores = 6; CpuGeneration = 10; CpuVendor = 'Intel'; CpuIsEntryLevel = $false
        RamTotalGB = 16; RamUsedPercent = 40; RamModules = 2; RamSlots = 2; RamFreeSlots = 0; RamType = 'DDR4'; RamSpeedMHz = 3200; RamLikelySoldered = $false
        SystemDiskType = 'SSD'; SystemDiskHealth = 'Healthy'; SystemDiskName = 'Test SSD'; SystemDiskSizeGB = 512; FreeGB = 200; FreePercent = 40
        HasBattery = $true; BatteryWearPercent = 5; StartupCount = 3
    }
    foreach ($k in $Override.Keys) { $base[$k] = $Override[$k] }
    [pscustomobject]$base
}

Write-Host 'Healthy modern laptop'
$r = @(Get-Findings (New-Facts))
Assert 'no findings' ($r.Count -eq 0)
Assert 'verdict says good news' ((Get-Verdict $r) -like 'Good news*')

Write-Host 'Old laptop with hard disk and 4 GB RAM'
$r = @(Get-Findings (New-Facts @{ SystemDiskType = 'HDD'; RamTotalGB = 4; RamFreeSlots = 1 }))
Assert 'HDD is the top finding' ($r[0].Title -like '*SSD*')
Assert 'RAM finding present' (@($r | Where-Object { $_.Title -like '*memory*' }).Count -eq 1)
Assert 'verdict names biggest win' ((Get-Verdict $r) -like 'Biggest win*')

Write-Host 'Soldered 4 GB RAM must not tell the user to buy RAM'
$r = @(Get-Findings (New-Facts @{ RamTotalGB = 4; RamType = 'LPDDR4'; RamLikelySoldered = $true }))
Assert 'marked probably not upgradable' (@($r | Where-Object { $_.Cost -eq 'Probably not upgradable' }).Count -eq 1)

Write-Host 'Failing drive outranks everything'
$r = @(Get-Findings (New-Facts @{ SystemDiskHealth = 'Warning'; SystemDiskType = 'HDD' }))
Assert 'backup warning first' ($r[0].Score -eq 100)

Write-Host 'Windows 10 on an old CPU suggests Linux'
$r = @(Get-Findings (New-Facts @{ IsWindows10 = $true; CpuGeneration = 6 }))
Assert 'Linux suggested' (($r | Where-Object { $_.Title -like '*Windows 10*' }).Action -like '*Linux*')

Write-Host 'Free fixes are labeled free'
$r = @(Get-Findings (New-Facts @{ FreeGB = 5; FreePercent = 3; StartupCount = 15; UptimeDays = 30 }))
Assert 'three free findings' (@($r | Where-Object { $_.IsFree }).Count -eq 3)

Write-Host 'Unreadable values never crash or cause false alarms'
$r = @(Get-Findings (New-Facts @{ RamTotalGB = $null; FreeGB = $null; FreePercent = $null; BatteryWearPercent = $null; UptimeDays = $null; SystemDiskHealth = $null }))
Assert 'no findings from nulls' ($r.Count -eq 0)

Write-Host 'Reports render and stay private'
$f = New-Facts @{ SystemDiskType = 'HDD' }
$fd = @(Get-Findings $f)
$txt = Get-TextReport $f $fd (Get-Verdict $fd)
$html = Get-HtmlReport $f $fd (Get-Verdict $fd)
Assert 'text contains repo link' ($txt -like "*$script:RepoUrl*")
Assert 'html is a full document' ($html -like '<!DOCTYPE html>*' -and $html -like '*</html>*')
Assert 'no computer or user name in text' ($txt -notlike "*$env:COMPUTERNAME*" -and $txt -notlike "*$env:USERNAME*")

Write-Host 'Safety: the script stays offline, read-only and ASCII-only'
$src = Get-Content "$PSScriptRoot\..\advisor.ps1" -Raw
Assert 'no network commands' ($src -notmatch 'Invoke-WebRequest|Invoke-RestMethod|WebClient|Start-BitsTransfer|Net\.Sockets|\bcurl\b|\bwget\b')
Assert 'no system-changing commands' ($src -notmatch 'Set-ItemProperty|New-ItemProperty|reg add|netsh|Stop-Service|Install-|Set-ExecutionPolicy')
Assert 'ASCII only (PowerShell 5.1 safe)' ($src -notmatch '[^\x00-\x7F]')

Write-Host 'Real hardware read does not crash and returns the key fields'
$real = Get-LaptopFacts
Assert 'model present' (-not [string]::IsNullOrWhiteSpace($real.Model))
Assert 'RAM readable' ($real.RamTotalGB -gt 0)
$realFindings = @(Get-Findings $real)
Assert 'every real finding has a title, advice and cost' (@($realFindings | Where-Object { -not $_.Title -or -not $_.Action -or -not $_.Cost }).Count -eq 0)

if ($script:fail -gt 0) { Write-Host "`n$script:fail test(s) failed" -ForegroundColor Red; exit 1 }
Write-Host "`nAll tests passed" -ForegroundColor Green
