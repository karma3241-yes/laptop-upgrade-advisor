<#
.SYNOPSIS
  Laptop Upgrade Advisor - tells you, in plain language, what to upgrade or fix
  to make your Windows laptop faster.

.DESCRIPTION
  Read-only. Needs no admin rights, no internet, no install. Nothing is changed
  and nothing is sent anywhere. It writes a report to your Desktop and copies a
  short, privacy-safe summary to your clipboard so you can paste it when asking
  for help online.

  Source: https://github.com/karma3241-yes/laptop-upgrade-advisor  (MIT license)

.PARAMETER OutDir
  Where to save the report files. Default: your Desktop.
.PARAMETER NoOpen
  Do not open the HTML report in your browser.
.PARAMETER NoClipboard
  Do not copy the summary to the clipboard.
.PARAMETER Json
  Print the raw facts and findings as JSON (for contributors) and exit.
#>
[CmdletBinding()]
param(
    [string]$OutDir = [Environment]::GetFolderPath('Desktop'),
    [switch]$NoOpen,
    [switch]$NoClipboard,
    [switch]$Json
)

$script:Version = '0.1.0'
$script:RepoUrl = 'https://github.com/karma3241-yes/laptop-upgrade-advisor'

# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------
function Try-Get {
    param([scriptblock]$Block)
    try { & $Block } catch { $null }
}

function New-Finding {
    param([int]$Score, [string]$Title, [string]$Why, [string]$Action, [string]$Cost, [bool]$IsFree = $false)
    [pscustomobject]@{
        Score  = $Score
        Title  = $Title
        Why    = $Why
        Action = $Action
        Cost   = $Cost
        IsFree = $IsFree
    }
}

# ---------------------------------------------------------------------------
# 1. Collect facts (read-only)
# ---------------------------------------------------------------------------
function Get-LaptopFacts {
    $f = [ordered]@{}

    $os  = Try-Get { Get-CimInstance Win32_OperatingSystem }
    $cs  = Try-Get { Get-CimInstance Win32_ComputerSystem }
    $cpu = Try-Get { Get-CimInstance Win32_Processor | Select-Object -First 1 }

    # Model (never the computer name or user name)
    $maker = if ($cs) { ([string]$cs.Manufacturer).Trim() } else { '' }
    $model = if ($cs) { ([string]$cs.Model).Trim() } else { '' }
    $f.Model = (("$maker $model").Trim())
    if (-not $f.Model) { $f.Model = 'Unknown model' }

    # Windows
    $f.OsName = if ($os) { ([string]$os.Caption).Trim() } else { 'Unknown' }
    $f.IsWindows10 = [bool]($f.OsName -match 'Windows 10')
    $f.UptimeDays = $null
    if ($os -and $os.LastBootUpTime) {
        $f.UptimeDays = [math]::Round(((Get-Date) - $os.LastBootUpTime).TotalDays, 1)
    }

    # CPU
    $f.CpuName = if ($cpu) { (([string]$cpu.Name) -replace '\s+', ' ').Trim() } else { 'Unknown' }
    $f.CpuCores = if ($cpu) { [int]$cpu.NumberOfCores } else { $null }
    $f.CpuGeneration = $null
    $f.CpuVendor = 'Other'
    if ($f.CpuName -match 'i[3579]-(\d{4,5})') {
        $digits = $Matches[1]
        $f.CpuVendor = 'Intel'
        $f.CpuGeneration = if ($digits.Length -eq 5) { [int]$digits.Substring(0, 2) } else { [int]$digits.Substring(0, 1) }
    }
    elseif ($f.CpuName -match 'Ryzen\s+\d\s+(\d)\d{3}') {
        $f.CpuVendor = 'AMD'
        $f.CpuGeneration = [int]$Matches[1]
    }
    $f.CpuIsEntryLevel = [bool]($f.CpuName -match 'Celeron|Pentium|Atom|Athlon|\bN\d{4}\b')

    # Memory
    $totalBytes = if ($cs) { [double]$cs.TotalPhysicalMemory } else { 0 }
    $f.RamTotalGB = if ($totalBytes -gt 0) { [math]::Round($totalBytes / 1GB, 1) } else { $null }
    $f.RamUsedPercent = $null
    if ($os -and $os.TotalVisibleMemorySize -gt 0) {
        $f.RamUsedPercent = [int][math]::Round(100 * (1 - ($os.FreePhysicalMemory / $os.TotalVisibleMemorySize)))
    }
    $modules = @(Try-Get { Get-CimInstance Win32_PhysicalMemory })
    $modules = @($modules | Where-Object { $_ })
    $arrays  = @(Try-Get { Get-CimInstance Win32_PhysicalMemoryArray })
    $arrays  = @($arrays | Where-Object { $_ })
    $f.RamModules = $modules.Count
    $slotSum = 0
    foreach ($a in $arrays) { $slotSum += [int]$a.MemoryDevices }
    $f.RamSlots = if ($slotSum -gt 0) { $slotSum } else { $null }
    $f.RamFreeSlots = $null
    if ($f.RamSlots -ne $null -and $f.RamModules -gt 0) {
        $f.RamFreeSlots = [math]::Max(0, $f.RamSlots - $f.RamModules)
    }
    $typeCode = 0
    $speed = $null
    if ($modules.Count -gt 0) {
        $typeCode = [int]$modules[0].SMBIOSMemoryType
        if ($typeCode -eq 0) { $typeCode = [int]$modules[0].MemoryType }
        $speed = $modules[0].ConfiguredClockSpeed
        if (-not $speed) { $speed = $modules[0].Speed }
    }
    $typeNames = @{ 20 = 'DDR'; 21 = 'DDR2'; 24 = 'DDR3'; 26 = 'DDR4'; 34 = 'DDR5'; 27 = 'LPDDR'; 28 = 'LPDDR2'; 29 = 'LPDDR3'; 30 = 'LPDDR4'; 35 = 'LPDDR5' }
    $f.RamType = if ($typeNames.ContainsKey($typeCode)) { $typeNames[$typeCode] } else { 'Unknown' }
    $f.RamSpeedMHz = $speed
    # Low-power (LPDDR) memory is practically always soldered to the board.
    $f.RamLikelySoldered = [bool]($f.RamType -like 'LPDDR*')

    # System drive
    $f.SystemDiskType = 'Unknown'
    $f.SystemDiskHealth = $null
    $f.SystemDiskName = $null
    $f.SystemDiskSizeGB = $null
    $sysLetter = ($env:SystemDrive).TrimEnd(':')
    $pd = Try-Get {
        $num = (Get-Partition -DriveLetter $sysLetter -ErrorAction Stop).DiskNumber
        Get-PhysicalDisk -ErrorAction Stop | Where-Object { [int]$_.DeviceId -eq [int]$num } | Select-Object -First 1
    }
    if (-not $pd) { $pd = Try-Get { Get-PhysicalDisk -ErrorAction Stop | Select-Object -First 1 } }
    if ($pd) {
        $f.SystemDiskName = (([string]$pd.FriendlyName) -replace '\s+', ' ').Trim()
        $f.SystemDiskHealth = [string]$pd.HealthStatus
        $f.SystemDiskSizeGB = [math]::Round([double]$pd.Size / 1GB, 0)
        if ([string]$pd.BusType -eq 'NVMe') { $f.SystemDiskType = 'SSD' }
        elseif ([string]$pd.MediaType -eq 'SSD') { $f.SystemDiskType = 'SSD' }
        elseif ([string]$pd.MediaType -eq 'HDD') { $f.SystemDiskType = 'HDD' }
        elseif ($f.SystemDiskName -match 'SSD|NVMe|Solid') { $f.SystemDiskType = 'SSD' }
    }
    $ld = Try-Get { Get-CimInstance Win32_LogicalDisk -Filter "DeviceID='$($env:SystemDrive)'" }
    $f.FreeGB = $null
    $f.FreePercent = $null
    if ($ld -and $ld.Size -gt 0) {
        $f.FreeGB = [math]::Round($ld.FreeSpace / 1GB, 1)
        $f.FreePercent = [int][math]::Round(100 * $ld.FreeSpace / $ld.Size)
    }

    # Battery
    $bat = Try-Get { Get-CimInstance Win32_Battery | Select-Object -First 1 }
    $f.HasBattery = [bool]$bat
    $f.BatteryWearPercent = $null
    if ($bat) {
        $design = Try-Get { (Get-CimInstance -Namespace root\wmi -ClassName BatteryStaticData -ErrorAction Stop | Select-Object -First 1).DesignedCapacity }
        $full   = Try-Get { (Get-CimInstance -Namespace root\wmi -ClassName BatteryFullChargedCapacity -ErrorAction Stop | Select-Object -First 1).FullChargedCapacity }
        if (-not ($design -gt 0 -and $full -gt 0)) {
            # Fallback: Windows' own battery report (works without admin rights).
            $tmp = Join-Path ([IO.Path]::GetTempPath()) ("lua-battery-{0}.xml" -f [guid]::NewGuid().ToString('N'))
            try {
                & powercfg.exe /batteryreport /xml /output $tmp 2>$null | Out-Null
                if (Test-Path $tmp) {
                    [xml]$x = Get-Content -Path $tmp -Raw
                    $b = @($x.BatteryReport.Batteries.Battery)[0]
                    $design = [double]$b.DesignCapacity
                    $full = [double]$b.FullChargeCapacity
                }
            }
            catch { }
            finally { Remove-Item -Path $tmp -Force -ErrorAction SilentlyContinue }
        }
        if ($design -gt 0 -and $full -gt 0) {
            $f.BatteryWearPercent = [math]::Max(0, [int][math]::Round(100 * (1 - ($full / $design))))
        }
    }

    # Startup apps
    $startup = @(Try-Get { Get-CimInstance Win32_StartupCommand })
    $f.StartupCount = @($startup | Where-Object { $_ }).Count

    [pscustomobject]$f
}

# ---------------------------------------------------------------------------
# 2. Decide (pure function - easy to unit test with fake hardware)
# ---------------------------------------------------------------------------
function Get-Findings {
    param([Parameter(Mandatory)]$F)
    $out = @()

    # Failing drive
    if ($F.SystemDiskHealth -and $F.SystemDiskHealth -notin @('Healthy', 'Unknown', '')) {
        $out += New-Finding 100 'Your main drive is reporting problems' `
            "Windows says the health of your main drive is '$($F.SystemDiskHealth)'. A failing drive can lose your files without warning." `
            'Back up your important files (photos, documents) to a USB drive or cloud storage today, then replace the drive.' `
            'Medium (about $30-60)'
    }

    # Hard disk -> SSD
    if ($F.SystemDiskType -eq 'HDD') {
        $out += New-Finding 95 'Replace the hard disk with an SSD' `
            'Windows is starting from a spinning hard disk. This is the most common reason older laptops feel slow, and moving to an SSD is often a night-and-day difference: faster startup, faster apps, less freezing.' `
            "Buy a 240-500 GB SSD that fits your model (most use a 2.5-inch SATA SSD), then clone or reinstall Windows onto it. Search '$($F.Model) SSD upgrade' for a step-by-step guide." `
            'Low-Medium (about $25-60)'
    }

    # RAM
    if ($F.RamTotalGB -ne $null) {
        $gb = $F.RamTotalGB
        $canAdd = ($F.RamFreeSlots -ne $null -and $F.RamFreeSlots -gt 0)
        if ($gb -le 4.5) {
            if ($F.RamLikelySoldered) {
                $out += New-Finding 40 'Low memory (RAM), and it looks soldered' `
                    "You have about $gb GB of RAM, which is tight for Windows today. Your memory type ($($F.RamType)) is normally soldered to the motherboard, so it probably cannot be upgraded." `
                    'Keep fewer browser tabs open, use a lighter browser, and disable startup apps. Check your model''s manual to confirm.' `
                    'Probably not upgradable'
            }
            else {
                $how = if ($canAdd) { 'You appear to have a free memory slot: add a matching stick.' } else { 'Replace the memory stick(s) with a larger one (for example 8 GB).' }
                $out += New-Finding 88 'Add more memory (RAM)' `
                    "You have about $gb GB of RAM. Windows and a web browser alone can use most of that, so the laptop has to keep swapping to the disk, which feels like constant slowness." `
                    "$how Search '$($F.Model) RAM upgrade' to find the exact type ($($F.RamType)) your model takes." `
                    'Low (about $15-40)'
            }
        }
        elseif ($gb -lt 8) {
            if (-not $F.RamLikelySoldered) {
                $out += New-Finding 60 'More memory (RAM) would help' `
                    "You have about $gb GB of RAM. 8 GB or more is a comfortable amount for browsing and office work." `
                    "Add or replace a memory stick. Search '$($F.Model) RAM upgrade' for the right type ($($F.RamType))." `
                    'Low (about $15-40)'
            }
        }
        elseif ($gb -lt 12 -and $F.RamUsedPercent -ne $null -and $F.RamUsedPercent -ge 85) {
            if (-not $F.RamLikelySoldered) {
                $out += New-Finding 45 'Memory is nearly full right now' `
                    "You have $gb GB of RAM and about $($F.RamUsedPercent)% is in use at this moment. Going to 16 GB would remove most slowdowns when many tabs or apps are open." `
                    "Add or replace a memory stick. Search '$($F.Model) RAM upgrade' for the right type ($($F.RamType))." `
                    'Low (about $20-50)'
            }
        }
    }

    # Windows 10 support ended
    if ($F.IsWindows10) {
        $oldCpu = ($F.CpuVendor -eq 'Intel' -and $F.CpuGeneration -ne $null -and $F.CpuGeneration -le 7) -or
                  ($F.CpuVendor -eq 'AMD' -and $F.CpuGeneration -ne $null -and $F.CpuGeneration -le 1)
        $act = if ($oldCpu) {
            'Your processor is probably too old for the official Windows 11 upgrade. A lightweight Linux (for example Linux Mint Xfce) is a free, safe way to keep using this laptop.'
        } else {
            'Check Settings > Windows Update to see if Windows 11 is offered for your laptop (it is a free upgrade if eligible). Back up your files first.'
        }
        $out += New-Finding 65 'Windows 10 no longer gets free security updates' `
            'Microsoft ended support for Windows 10 on October 14, 2025. Without updates, new security problems stay unfixed, which matters for banking and email.' `
            $act `
            'Free (or check Microsoft''s current options)' $true
    }

    # Low disk space
    if ($F.FreePercent -ne $null -and ($F.FreePercent -lt 15 -or $F.FreeGB -lt 20)) {
        $out += New-Finding 60 'Your main drive is almost full' `
            "Only $($F.FreeGB) GB ($($F.FreePercent)%) is free on your main drive. Windows slows down a lot when it has no room to work, and updates can fail." `
            'Open Settings > System > Storage and turn on Storage Sense, delete temporary files, uninstall programs you do not use, and move photos and videos to an external drive.' `
            'Free' $true
    }

    # Battery wear
    if ($F.BatteryWearPercent -ne $null) {
        if ($F.BatteryWearPercent -ge 40) {
            $out += New-Finding 55 'The battery holds much less charge than when new' `
                "Your battery can hold about $(100 - $F.BatteryWearPercent)% of its original charge, so it drains fast and may shut off suddenly." `
                "Replace the battery. Search '$($F.Model) replacement battery' and prefer the manufacturer's or a well-reviewed part." `
                'Medium (about $30-80)'
        }
        elseif ($F.BatteryWearPercent -ge 25) {
            $out += New-Finding 20 'The battery is wearing out' `
                "Your battery can hold about $(100 - $F.BatteryWearPercent)% of its original charge. It still works, but runtime is noticeably shorter." `
                'No action needed yet. Plan for a replacement battery in the next year or two.' `
                'Later (about $30-80)'
        }
    }

    # Startup apps
    if ($F.StartupCount -ge 12) {
        $out += New-Finding 45 'Too many apps start with Windows' `
            "$($F.StartupCount) programs launch at startup. Each one uses memory and slows the first minutes after you turn the laptop on." `
            'Press Ctrl+Shift+Esc, open the Startup apps tab, and Disable the ones you do not need right away (leave security software on).' `
            'Free' $true
    }
    elseif ($F.StartupCount -ge 8) {
        $out += New-Finding 25 'A few apps could be removed from startup' `
            "$($F.StartupCount) programs launch at startup. Trimming them can make the laptop ready faster." `
            'Press Ctrl+Shift+Esc, open the Startup apps tab, and Disable the ones you do not need right away.' `
            'Free' $true
    }

    # Long uptime
    if ($F.UptimeDays -ne $null -and $F.UptimeDays -ge 14) {
        $out += New-Finding 20 'Restart your laptop' `
            "It has been running for $([math]::Floor($F.UptimeDays)) days without a restart. Restarting clears memory leaks and finishes pending updates." `
            'Choose Start > Power > Restart (not Shut down; Windows keeps a partial state on shut down).' `
            'Free' $true
    }

    # Old or entry-level CPU (cannot be upgraded; sets expectations)
    $cpuOld = ($F.CpuVendor -eq 'Intel' -and $F.CpuGeneration -ne $null -and $F.CpuGeneration -le 5) -or
              ($F.CpuVendor -eq 'AMD' -and $F.CpuGeneration -ne $null -and $F.CpuGeneration -le 1)
    if ($cpuOld -or $F.CpuIsEntryLevel) {
        $out += New-Finding 10 'The processor is on the slower side' `
            "Your processor ($($F.CpuName)) is $(if ($cpuOld) { 'quite old' } else { 'an entry-level model' }). Laptop processors are almost always soldered, so this cannot be upgraded." `
            'The fixes above (SSD, memory, startup apps) are still the best way to feel a difference. Expect limits with video calls and heavy websites.' `
            'Not upgradable'
    }

    @($out | Sort-Object -Property Score -Descending)
}

function Get-Verdict {
    param($Findings)
    $top = @($Findings | Where-Object { $_.Score -ge 40 })
    if ($top.Count -eq 0) {
        return 'Good news: nothing big stands out in the hardware. If it still feels slow, the cause is probably software (too many browser tabs or extensions, malware, or a Windows that needs a reset).'
    }
    $first = $top[0]
    if ($first.Score -ge 80) { return "Biggest win: $($first.Title)." }
    return "A few fixes would help, starting with: $($first.Title)."
}

# ---------------------------------------------------------------------------
# 3. Reports
# ---------------------------------------------------------------------------
function Format-FactLines {
    param($F)
    $ram = if ($F.RamTotalGB -ne $null) {
        $extra = @()
        if ($F.RamType -ne 'Unknown') { $extra += $F.RamType }
        if ($F.RamSpeedMHz) { $extra += "$($F.RamSpeedMHz) MHz" }
        if ($F.RamFreeSlots -ne $null) { $extra += "$($F.RamFreeSlots) free slot(s)" }
        if ($F.RamLikelySoldered) { $extra += 'likely soldered' }
        "$($F.RamTotalGB) GB" + $(if ($extra.Count) { ' (' + ($extra -join ', ') + ')' } else { '' })
    } else { 'Could not read' }
    $disk = if ($F.SystemDiskName) { "$($F.SystemDiskType) - $($F.SystemDiskName), $($F.SystemDiskSizeGB) GB, health: $($F.SystemDiskHealth)" } else { 'Could not read' }
    $free = if ($F.FreeGB -ne $null) { "$($F.FreeGB) GB free ($($F.FreePercent)%)" } else { 'Could not read' }
    $bat  = if (-not $F.HasBattery) { 'No battery detected' }
            elseif ($F.BatteryWearPercent -ne $null) { "Holds about $(100 - $F.BatteryWearPercent)% of its original charge" }
            else { 'Could not read battery health' }
    @(
        @('Model', $F.Model),
        @('Windows', $F.OsName),
        @('Processor', $F.CpuName),
        @('Memory (RAM)', $ram),
        @('Main drive', $disk),
        @('Free space', $free),
        @('Battery', $bat),
        @('Startup apps', "$($F.StartupCount)")
    )
}

function Get-TextReport {
    param($F, $Findings, [string]$Verdict)
    $sb = New-Object System.Text.StringBuilder
    [void]$sb.AppendLine("Laptop Upgrade Advisor report (v$($script:Version))")
    [void]$sb.AppendLine('')
    foreach ($row in (Format-FactLines $F)) { [void]$sb.AppendLine(('{0,-13} {1}' -f ($row[0] + ':'), $row[1])) }
    [void]$sb.AppendLine('')
    [void]$sb.AppendLine("Verdict: $Verdict")
    $n = 0
    foreach ($x in $Findings) {
        $n++
        [void]$sb.AppendLine('')
        [void]$sb.AppendLine("$n. $($x.Title)  [$($x.Cost)]")
        [void]$sb.AppendLine("   $($x.Why)")
    }
    [void]$sb.AppendLine('')
    [void]$sb.AppendLine("Made with Laptop Upgrade Advisor (free, open source, private): $($script:RepoUrl)")
    $sb.ToString()
}

function Get-HtmlReport {
    param($F, $Findings, [string]$Verdict)
    $e = { param($s) [System.Net.WebUtility]::HtmlEncode([string]$s) }
    $rows = (Format-FactLines $F | ForEach-Object { "<tr><th>$(& $e $_[0])</th><td>$(& $e $_[1])</td></tr>" }) -join "`n"
    $cards = if ($Findings.Count -eq 0) { '<p>Nothing to fix in the hardware.</p>' } else {
        ($Findings | ForEach-Object -Begin { $i = 0 } -Process {
            $i++
            $tag = if ($_.IsFree) { 'free' } else { 'paid' }
            @"
<div class="card $tag">
  <div class="num">$i</div>
  <div class="body">
    <h3>$(& $e $_.Title) <span class="cost">$(& $e $_.Cost)</span></h3>
    <p><b>Why:</b> $(& $e $_.Why)</p>
    <p><b>What to do:</b> $(& $e $_.Action)</p>
  </div>
</div>
"@
        }) -join "`n"
    }
    $text = & $e (Get-TextReport $F $Findings $Verdict)
    @"
<!DOCTYPE html>
<html lang="en"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Laptop Upgrade Advisor - report</title>
<style>
 body{font-family:Segoe UI,Arial,sans-serif;background:#f4f6f8;color:#1b2430;margin:0;padding:24px}
 .wrap{max-width:820px;margin:0 auto}
 h1{margin:0 0 4px} .sub{color:#5b6775;margin-bottom:20px}
 .verdict{background:#0f3d6b;color:#fff;border-radius:12px;padding:18px 22px;font-size:1.15rem;margin-bottom:22px}
 table{width:100%;border-collapse:collapse;background:#fff;border-radius:12px;overflow:hidden;margin-bottom:22px}
 th,td{text-align:left;padding:9px 14px;border-bottom:1px solid #e6eaee;vertical-align:top}
 th{width:150px;color:#5b6775;font-weight:600}
 .card{display:flex;gap:14px;background:#fff;border-radius:12px;padding:16px;margin-bottom:12px;border-left:6px solid #d9822b}
 .card.free{border-left-color:#2e9e5b}
 .num{font-size:1.4rem;font-weight:700;color:#9aa5b1}
 h3{margin:0 0 6px;font-size:1.05rem} .cost{font-weight:600;font-size:.8rem;background:#eef1f4;border-radius:20px;padding:2px 10px;margin-left:6px;white-space:nowrap}
 p{margin:6px 0} pre{background:#fff;border-radius:12px;padding:14px;white-space:pre-wrap;font-size:.85rem}
 .foot{color:#5b6775;font-size:.85rem;margin-top:24px}
</style></head><body><div class="wrap">
<h1>Laptop Upgrade Advisor</h1>
<div class="sub">Your laptop, explained. Nothing was changed and nothing was sent anywhere.</div>
<div class="verdict">$(& $e $Verdict)</div>
<h2>What I found</h2>
<table>
$rows
</table>
<h2>What to do (biggest impact first)</h2>
$cards
<h2>Asking for help online?</h2>
<p>Copy this short summary into your post. It contains no name, serial number or personal data.</p>
<pre>$text</pre>
<div class="foot">Prices are rough US-dollar estimates and vary by country. Always confirm that a part fits your exact model before buying.<br>
Laptop Upgrade Advisor v$($script:Version) - free and open source: <a href="$($script:RepoUrl)">$($script:RepoUrl)</a></div>
</div></body></html>
"@
}

# ---------------------------------------------------------------------------
# 4. Main
# ---------------------------------------------------------------------------
function Invoke-Advisor {
    $facts = Get-LaptopFacts
    $findings = @(Get-Findings $facts)
    $verdict = Get-Verdict $findings

    if ($Json) {
        [pscustomobject]@{ Version = $script:Version; Facts = $facts; Findings = $findings; Verdict = $verdict } | ConvertTo-Json -Depth 5
        return
    }

    Write-Host ''
    Write-Host '  LAPTOP UPGRADE ADVISOR' -ForegroundColor Cyan
    Write-Host '  Read-only. Nothing is changed. Nothing leaves this laptop.' -ForegroundColor DarkGray
    Write-Host ''
    foreach ($row in (Format-FactLines $facts)) {
        Write-Host ('  {0,-14}' -f $row[0]) -NoNewline -ForegroundColor DarkGray
        Write-Host $row[1]
    }
    Write-Host ''
    Write-Host "  $verdict" -ForegroundColor Yellow
    Write-Host ''
    $n = 0
    foreach ($x in $findings) {
        $n++
        $color = if ($x.IsFree) { 'Green' } else { 'White' }
        Write-Host ("  {0}. {1}  [{2}]" -f $n, $x.Title, $x.Cost) -ForegroundColor $color
    }

    $html = Get-HtmlReport $facts $findings $verdict
    $text = Get-TextReport $facts $findings $verdict
    $htmlPath = Join-Path $OutDir 'Laptop-Advisor-Report.html'
    $textPath = Join-Path $OutDir 'Laptop-Advisor-Report.txt'
    Set-Content -Path $htmlPath -Value $html -Encoding UTF8
    Set-Content -Path $textPath -Value $text -Encoding UTF8

    Write-Host ''
    Write-Host "  Full report saved: $htmlPath" -ForegroundColor Cyan
    if (-not $NoClipboard) {
        try { Set-Clipboard -Value $text; Write-Host '  A short summary was copied - paste it when asking for help online.' -ForegroundColor Cyan } catch { }
    }
    if (-not $NoOpen) { try { Start-Process $htmlPath } catch { } }
    Write-Host ''
}

if ($MyInvocation.InvocationName -ne '.') {
    try { Invoke-Advisor }
    catch {
        Write-Host ''
        Write-Host '  Sorry, something went wrong while reading your laptop.' -ForegroundColor Red
        Write-Host "  $($_.Exception.Message)" -ForegroundColor Red
        Write-Host "  Please report it so it can be fixed: $($script:RepoUrl)/issues" -ForegroundColor Yellow
        exit 1
    }
}
