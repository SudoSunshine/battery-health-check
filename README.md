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
