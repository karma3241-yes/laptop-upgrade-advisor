# Contributing

Thanks for helping! The goal is simple: **one task, done really well, with zero friction
for non-technical users.**

## Ground rules

- Read-only. The tool must never change the user's system.
- No network access, no telemetry, ever.
- Works without admin rights, on Windows PowerShell 5.1 (the one built into Windows).
- Keep `advisor.ps1` **ASCII-only** (PowerShell 5.1 misreads BOM-less UTF-8). No curly quotes or
  em dashes in the script.
- Plain language. Write for someone who has never opened Task Manager. No jargon without
  explaining it.
- Never guess confidently. If the data could be wrong (for example soldered RAM), say "probably".

## Good first contributions

- Run the tool on your laptop. If anything looks wrong, open an issue with the output of
  `advisor.ps1 -Json` (it contains no personal data).
- Add or tune a rule in `Get-Findings` and a test for it in `tests/Test-Findings.ps1`.
- Improve wording of a recommendation.
- Translations (the report text is built in `Get-Findings` and `Get-HtmlReport`).

## How to work on it

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File tests\Test-Findings.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File advisor.ps1 -NoOpen -NoClipboard
```

`Get-Findings` is a pure function: it takes a facts object and returns recommendations, so
you can test it with fake hardware, without owning that hardware. Add a case to the test file
for every rule you add or change.

Open a pull request describing what the change does and which laptop(s) you tried it on.
