# Laptop Upgrade Advisor

**Is your Windows laptop slow? Find out what to upgrade or fix, in plain language, in 10 seconds.**

Free, open source, private. No install. No admin rights. No internet. No account.

**Website and guides: https://karma3241-yes.github.io/laptop-upgrade-advisor/**

[![tests](https://github.com/karma3241-yes/laptop-upgrade-advisor/actions/workflows/test.yml/badge.svg)](https://github.com/karma3241-yes/laptop-upgrade-advisor/actions/workflows/test.yml)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)
![Platform: Windows 10/11](https://img.shields.io/badge/platform-Windows%2010%20%7C%2011-0078d4)
![No telemetry](https://img.shields.io/badge/telemetry-none-brightgreen)

Most tools show you a wall of numbers. This one gives you a **verdict**:

```
  Model         ASUSTeK COMPUTER INC. Vivobook ...
  Windows       Microsoft Windows 11 Home
  Memory (RAM)  3.9 GB (DDR3, 1600 MHz, 1 free slot(s))
  Main drive    HDD - ST500LM021, 465 GB, health: Healthy
  Battery       Holds about 48% of its original charge

  Biggest win: Replace the hard disk with an SSD.

  1. Replace the hard disk with an SSD  [Low-Medium (about $25-60)]
  2. Add more memory (RAM)              [Low (about $15-40)]
  3. The battery holds much less charge than when new  [Medium (about $30-80)]
  4. Too many apps start with Windows   [Free]
```

(Illustrative example of what an old laptop might see, not a real machine. Your own report opens in your browser with a full
explanation of *why* and *what to do* for each item.)

## How to use it (30 seconds)

1. Click the green **Code** button above, then **Download ZIP** (or grab it from
   [Releases](../../releases)).
2. Unzip it.
3. Double-click **`Run-Advisor.bat`**.

If Windows shows a blue "Windows protected your PC" box, click **More info**, then
**Run anyway**. This appears for any program not signed by a big company. The whole
program is one readable script, [`advisor.ps1`](advisor.ps1), so you (or a friend who
knows computers) can read exactly what it does.

## What it checks

| Check | Why it matters |
|---|---|
| Hard disk vs SSD, and drive health | The #1 cause of slow old laptops. Warns you to back up if the drive is failing. |
| Memory (RAM): amount, type, free slots, soldered or not | Tells you if adding RAM is possible, and does **not** tell you to buy RAM that is soldered on. |
| Free disk space | Windows crawls when the drive is nearly full. |
| Battery wear | Know if a new battery is worth it. |
| Startup apps | Free speed-up. |
| Windows 10 end of support | Security matters. Suggests Windows 11 or a lightweight Linux for old CPUs. |
| Old or entry-level processor | Sets expectations: it cannot be upgraded. |

Every recommendation is ranked by impact, has a rough cost, and is marked **Free** when it
costs nothing.

## Asking for help online?

The tool copies a short summary to your clipboard. Paste it into your post on
[r/techsupport](https://www.reddit.com/r/techsupport/), a forum, or a chat with a friend, and
whoever helps you can see your hardware at a glance. The summary contains **no** computer name,
user name, serial number or IP address.

## Privacy and safety

- **Exactly what it reads** is listed in [docs/WHAT-IT-READS.md](docs/WHAT-IT-READS.md), and tests
  check on every change that the script stays offline and read-only.
- **Read-only.** It never changes, installs, or deletes anything.
- **Offline.** It makes no network connections and has no telemetry. Read the code to check.
- **Local report.** Files are written to your Desktop only (`Laptop-Advisor-Report.html` / `.txt`).

## Limits (honest)

- Windows 10 and 11 only (for now).
- Prices are rough US-dollar estimates.
- It can say your RAM is probably soldered, but always confirm with your laptop's manual
  before buying a part. Search `<your model> RAM upgrade`.
- It cannot see inside a laptop: a few models report unusual hardware data. If the result
  looks wrong, please [open an issue](../../issues/new/choose) and paste the output.

## For contributors

Contributions are very welcome, especially: more laptop models and edge cases, translations,
and plain-language improvements. See [CONTRIBUTING.md](CONTRIBUTING.md).

```powershell
# run the tests (no dependencies)
powershell -NoProfile -ExecutionPolicy Bypass -File tests\Test-Findings.ps1

# print the raw facts and findings as JSON
powershell -NoProfile -ExecutionPolicy Bypass -File advisor.ps1 -Json
```

The design and the reasoning behind it are in
[`docs/superpowers/specs`](docs/superpowers/specs/2026-12-20-laptop-upgrade-advisor-design.md).

## Roadmap

- [ ] Signed `.exe` release and `winget` / Scoop packages
- [ ] "Why is my Wi-Fi slow?" explainer
- [ ] Translations
- [ ] Linux support

## How it was made

This project was written with the help of AI tools (Claude, by Anthropic) and directed,
tested and published by its author. Everything is open: read the code, the
[design doc](docs/superpowers/specs/2026-12-20-laptop-upgrade-advisor-design.md) and the tests,
and report anything that looks wrong.

## License

[MIT](LICENSE). Free to use, copy, change and share, forever.

If this helped you, a star on the repo helps other people find it.
