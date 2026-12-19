# Exactly what Laptop Upgrade Advisor reads and writes

Short version: it asks Windows about your hardware, prints advice, and saves two report
files. It does not use the network, change settings, or install anything. You can check every
claim below by reading [`advisor.ps1`](../advisor.ps1) (one file) and running the tests.

## What it reads (all read-only)

| Windows source | What is taken from it | Used for |
|---|---|---|
| `Win32_ComputerSystem` | Manufacturer, model, total RAM size | Model name in the report; search hints like "<model> RAM upgrade" |
| `Win32_OperatingSystem` | Windows name, last boot time, free/total memory | Windows 10 check, uptime, how full memory is right now |
| `Win32_Processor` | Processor name, core count | Age / entry-level hint |
| `Win32_PhysicalMemory` | Number of sticks, memory type (DDR3/DDR4/LPDDR...), speed | RAM type, "likely soldered" check |
| `Win32_PhysicalMemoryArray` | Number of memory slots | Free-slot count |
| `Get-Partition`, `Get-PhysicalDisk` | Which disk holds Windows; its name, size, health, bus type, media type | HDD vs SSD, drive health |
| `Win32_LogicalDisk` | Free and total space of the Windows drive | Low-disk-space check |
| `Win32_Battery`, `root\wmi` `BatteryStaticData` / `BatteryFullChargedCapacity` | Whether a battery exists; designed vs full-charge capacity | Battery wear percentage |
| `powercfg /batteryreport /xml` (fallback only) | Two numbers: design and full-charge capacity | Battery wear when the above is unreadable. The temporary file it writes is deleted straight away. |
| `Win32_StartupCommand` | A count of startup entries (names are not stored) | Startup-apps check |

## What it does NOT read or record

Your computer name, Windows user name, serial numbers, product keys, IP or MAC addresses,
Wi-Fi names or passwords, browsing history, files, documents, photos, installed program names,
or anything from other drives. The shareable summary contains only the lines you see in the
report: model, Windows version, processor, RAM, main drive, free space, battery, startup count
and the verdict.

## What it writes or does

- `Laptop-Advisor-Report.html` and `Laptop-Advisor-Report.txt` in your Desktop folder (or
  `-OutDir`). Overwritten on each run.
- Copies the short text summary to the clipboard (skip with `-NoClipboard`).
- Opens the HTML report in your browser (skip with `-NoOpen`).
- A temporary battery-report file, deleted immediately.

## What it never does

- No network access: no web requests, no uploads, no update checks, no telemetry.
- No changes to settings, the registry, drivers, files or programs.
- No admin rights needed or requested.

## Check it yourself

Search the script for anything that could talk to the internet or change your system. Each
should return nothing (or only the report-writing lines listed above):

```powershell
Select-String -Path advisor.ps1 -Pattern 'Invoke-WebRequest|Invoke-RestMethod|WebClient|BitsTransfer|Net\.Sockets|curl|wget'
Select-String -Path advisor.ps1 -Pattern 'Set-ItemProperty|New-ItemProperty|reg add|netsh|Stop-Service|Install-'
```

The same checks run automatically in `tests\Test-Findings.ps1` and on every change through
GitHub Actions, so a pull request that adds network access fails the build.
