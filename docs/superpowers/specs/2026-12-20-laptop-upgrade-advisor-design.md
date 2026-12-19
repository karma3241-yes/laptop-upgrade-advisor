# Laptop Upgrade Advisor - Design

Date: 2026-12-20
Status: Approved by the project owner (conversation, 2026-12-20)

## Intent and why

Millions of people keep old Windows laptops for years and cannot tell whether
the slowness is fixable, or which fix is worth the money. Existing tools
(CrystalDiskInfo, HWiNFO, Speccy) show raw numbers but never give a verdict.

Laptop Upgrade Advisor reads a laptop's hardware, then says in plain language
what is slowing it down and which upgrade or free fix will help most. It exists
to give something useful back to the community: free, open source, private.

## Goals

- One task done well: "What should I upgrade or fix on this laptop?"
- Zero friction: download, double-click, read the answer. No install, no admin
  rights, no account, no internet.
- Plain language a non-technical person understands, ranked by impact, with
  rough cost and a "free" label on fixes that cost nothing.
- Shareable: a privacy-safe text summary (copied to the clipboard) that people
  paste into help forums. This is also the main way the project spreads.
- Trustworthy: readable source, read-only, no network, no telemetry.

## Non-goals (v1)

- Linux / macOS support, Wi-Fi diagnosis, automatic fixes or cleaning,
  benchmarking, driver updates, live monitoring.

## Anti-goals (a failure even if it technically works)

- Anything that changes the user's system or phones home.
- Scary, jargon-heavy, or false-alarm output. A wrong "buy this" is worse than
  no answer; when unsure the tool says it is unsure.
- Upselling or affiliate links.

## Constraints

- Windows 10 / 11, Windows PowerShell 5.1 (ships with Windows), no extra
  modules. Script files stay ASCII-only so PowerShell 5.1 reads them correctly.
- Must work without administrator rights; any reading that needs elevation
  degrades gracefully ("could not read").
- MIT license.

## Approaches considered

| | Approach | Trade-off |
|---|---|---|
| A (chosen) | PowerShell script + double-click `.bat` launcher | No install, uses Windows' own tools, source is readable (builds trust). Some people are wary of scripts. |
| B | Python packaged as `.exe` | Friendlier to run, but antivirus false positives and a large file. |
| C | Compiled Go `.exe` | Small and fast, but an unknown `.exe` to users and adds a toolchain. |

The owner delegated the how and asked for least setup and least friction, so A
was chosen. A signed `.exe` can be added later without changing the logic.

## Design

**Run:** `Run-Advisor.bat` starts `advisor.ps1` with a process-scoped execution
policy bypass (needed because downloaded scripts are otherwise blocked).

**Collect (read-only, CIM/WMI):** model, Windows version, CPU, RAM total /
modules / slots / type, RAM used %, system drive type (HDD/SSD/NVMe) and health,
free disk space, battery wear, number of startup apps, uptime.

**Decide:** a pure function `Get-Findings` turns the facts into a list of
findings, each with a score (impact), plain-language why, concrete action, and
cost label. It is pure so it can be unit-tested with fake hardware.

**Rules (initial):** failing drive (100), HDD system drive (95), RAM <= 4 GB
(88), Windows 10 end of support (65), RAM 4-8 GB (60), low free space (60),
worn battery (55), RAM 8 GB under pressure (45), too many startup apps (45),
long uptime (20), old CPU (info). Soldered RAM (LPDDR) is detected and
reported as "probably not upgradable" rather than recommending a purchase.

**Output:** console summary; `Laptop-Advisor-Report.html` and `.txt` on the
Desktop; the text summary is copied to the clipboard. The summary includes the
model but never the computer name, user name, serials, or IP addresses.

## Visibility plan

README with a clear one-line promise and a sample report; GitHub topics; a
one-page GitHub Pages site targeting searches like "why is my laptop slow" and
"should I upgrade RAM or SSD"; a shareable report that carries the repo link;
listing on winget / Scoop / AlternativeTo; a drafted Reddit post and Show HN.

## Left to the builder / later

- Price ranges are rough USD estimates and labeled as such.
- Possible v2: Wi-Fi explainer, signed `.exe`, translations, Linux support.
