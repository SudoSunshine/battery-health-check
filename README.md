# Battery Health Check

![Shell](https://img.shields.io/badge/Shell-bash-4EAA25?logo=gnubash&logoColor=white)
![License](https://img.shields.io/badge/License-MIT-blue)
![Version](https://img.shields.io/badge/Version-2.7-yellow)
![Jamf Pro](https://img.shields.io/badge/Jamf%20Pro-Self%20Service-orange)
![macOS](https://img.shields.io/badge/macOS-13.0%2B-lightgrey?logo=apple)

A Jamf Pro Self Service script that shows a MacBook's battery health in a dialog. If macOS recommends service, it offers Apple's coverage check.

## What it shows

- Failure status and macOS battery condition
- Cycle count (with the design limit, where macOS reports it)
- Current charge and power source
- Battery age, when macOS reports the manufacture date

## Reading the results

| Line in the dialog | What it means |
|---|---|
| **No Failure Detected ✓** | macOS reports no permanent battery failure |
| **Battery Failure Detected ✗** | macOS reports a permanent battery failure |
| **Status Unknown ⚠** | The failure flag could not be read. A caution line is added. |
| **Health Status: Normal ✓** | macOS reports the battery condition as Normal |
| **Health Status: Service Recommended ⚠** (or Replace Soon, Replace Now, Service Battery) | macOS wants the battery serviced. The coverage button is offered. |
| **Health Status: Unknown** | macOS did not report a condition |
| **Cycle Count: 528 of 1000** | Cycles used, and the design limit. The limit is left out on Macs that don't report it. |
| **Current Charge: 100%** | Current capacity as a share of max capacity. Capped at 100%. Shows Unknown if it can't be read. |
| **Power: AC Power (charged)** | Power source and charging state, from `pmset` |
| **Battery Age: 4.2 years** | Age since the manufacture date. Left out if macOS doesn't report a valid date. |

**When the coverage button is offered:** the dialog shows **Check Coverage** and **Close** when either the macOS condition is a service value, or a permanent failure is reported. **Check Coverage** opens Apple's coverage page for the logged-in user. Otherwise the dialog has one **OK** button and no link.

**Exit codes** (shown in the Jamf policy log):

| Code | Meaning |
|---|---|
| 0 | Success |
| 1 | jamfHelper missing, not executable, or outside `/Library/` |
| 2 | No battery found (desktop Mac) |
| 3 | Battery data could not be read |

## Requirements

- macOS 13.0 or later
- Jamf Pro agent
- A MacBook. Desktop Macs get a "no battery" message and exit.

## Setup in Jamf Pro

1. Go to **Settings > Computer Management > Scripts**, click **New**, and upload `battery_health_check.sh`.
2. Create a policy with the script, scope it to MacBooks, and enable **Self Service**.
3. Leave the parameters blank for the defaults.

| Parameter | Default | What it does |
|---|---|---|
| `$4` | Jamf's jamfHelper | Path to jamfHelper. Must be an executable under `/Library/` |
| `$5` | Apple coverage page | Coverage URL (must start with `https://`) |
| `$6` | System battery icon | Battery icon path |
| `$7` | Auto-detected | Coverage icon path |

## Version history

See [CHANGELOG.md](CHANGELOG.md).

## License

[MIT](LICENSE)
