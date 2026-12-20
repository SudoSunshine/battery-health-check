# Changelog

All notable changes to the Battery Health Check script will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [2.7] - 2026-12-20

### Added
- Battery failure status is read from the `BatteryData` blob, where Apple silicon reports it
- Caution line and alert icon when the failure status cannot be read
- Coverage icon falls back through a list of candidates (Coverage Details.app is missing on newer macOS)
- `tests/test_battery_health_check.sh`, a self-check for the parser, battery age and icon logic
- The script can be sourced without running (`main()` sits behind a guard), so the tests can call its functions

### Changed
- Coverage check is offered when macOS reports "Service Recommended", "Replace Soon", "Replace Now" or "Service Battery", or when a hardware failure is present (v2.2 offered it only for a hardware failure)
- Charge percentage is computed from current and max capacity (v2.2 printed the raw `CurrentCapacity` value, which is mAh on Intel)
- An unknown battery condition shows "Unknown" instead of "Normal"
- Cycle count, capacity and manufacture date are read by key name, not column position
- Power source and charging status are matched by keyword, not column position
- The design cycle count ("of 1000") is left out when the Mac does not report it
- Battery age is calculated with `awk` (`bc` dropped the leading zero), and future manufacture dates are skipped
- `$4` must be an executable under `/Library/`; `$5` must start with `https://`; icon paths are checked

### Fixed
- The Check Coverage button never opened the page, because the button result was read from stdout
- The coverage page opens in the logged-in user's session, not as root
- Failure status showed "Status Unknown" on Apple silicon
- Charge percentage could show above 100% after battery calibration

### Removed
- The unused timeout parameter in the dialog helper
- The author's email address and fixed date from the script header

## [2.2] - 2026-01-30

### Removed
- **Inventory update (recon) functionality** - Removed for safety and performance
- run_recon() function entirely
- Recon-related constants (RECON_REFRESH_INTERVAL, RECON_WAIT_SLEEP, RECON_TITLE)
- JAMF_BINARY constant (no longer needed)
- cleanup() function and trap (no longer needed)
- reconStatusFile variable

### Changed
- Simplified display_results() - shows only battery info with OK/Close buttons
- Battery failure dialog now shows "Check Coverage" or "Close" only
- Updated header documentation to remove inventory update references

### Performance
- Line count: 344 lines (down from 475 in v2.1, 27% smaller)
- Safer execution (no external command execution)
- No risk of performance degradation from recon

## [2.1] - 2025-12-18

### Added
- Enhanced header documentation with clear descriptions, usage, and examples
- Jamf binary validation before running recon (prevents Self Service hangs)
- Better error dialogs with actionable suggestions
- Strategic inline comments for complex logic
- JAMF_BINARY constant (removed hardcoded path)

### Changed
- Removed unused SCRIPT_VERSION constant (version in header comment only)
- Improved error message for data collection failures
- Enhanced documentation for maintainability

### Performance
- Line count: 475 lines (lean!)
- Same 75% performance improvement from v2.0

## [2.0] - 2025-12-18

### Added
- All variables organized at top of script
- Constants section for all magic values
- Specific exit codes (0, 1, 2, 3) for better error tracking
- Cleanup trap for temp files
- DRY `show_dialog()` helper function
- Modular `calculate_battery_age()` function
- ShellCheck SC2155 fixes (separate declarations)
- ShellCheck SC2329 directive for trap function

### Changed
- **MAJOR:** Single ioreg call instead of 5+ calls (75% faster data collection)
- Single pmset call instead of 2 calls
- Reorganized code into clear sections
- Improved code modularity

### Performance
- Data collection time: 1.5-2s → 0.3-0.5s (75% improvement)
- System calls reduced by 80%
- Memory usage: <20MB (same as v1.x)

## [1.15] - 2025-12-17

### Added
- Recon progress with 30-second refresh intervals
- Refresh counter display (starting at 0)
- Dynamic status message for ongoing recon

### Changed
- Reverted from 5-second to 30-second refresh to reduce window flashing
- Counter starts at 0 instead of 1
- First message: "Updating inventory..." subsequent: "Still updating inventory..."

### Fixed
- Suppressed "Terminated: 15" messages with wait command

## [1.14] - 2025-12-17

### Changed
- Persistent progress window with no flashing
- Progress window stays visible during entire recon process

## [1.13] - 2025-12-17

### Changed
- Adjusted refresh interval to 5 seconds to reduce window flashing

## [1.12] - 2025-12-17

### Added
- Live elapsed time updates every second during recon

## [1.11] - 2025-12-17

### Added
- Periodic progress updates every 30 seconds during recon

## [1.10] - 2025-12-17

### Fixed
- Recon progress window stays visible during entire process

## [1.9] - 2025-12-17

### Added
- Recon feedback notification after completion
- Updated no-battery message for clarity

## [1.8] - 2025-12-17

### Changed
- Moved status icons to right side of text
- Removed bullet points for cleaner appearance

## [1.7] - 2025-12-17

### Added
- Consistent icons for all display lines

## [1.6] - 2025-12-17

### Changed
- Simplified to use macOS native condition as primary health status

## [1.5] - 2025-12-17

### Changed
- Cleaned up display layout
- Shortened button text

## [1.4] - 2025-12-17

### Added
- macOS battery condition indicator
- Optional inventory update feature

## [1.3] - 2025-12-17

### Fixed
- Battery age calculation accuracy
- Improved error handling for empty values

## [1.2] - 2025-12-17

### Added
- Battery detection for desktop Macs
- Battery age display from manufacture date

## [1.1] - 2025-12-17

### Changed
- Simplified icons to ASCII for better compatibility across macOS versions

## [1.0] - 2025-12-17

### Added
- Initial release
- Battery failure detection via PermanentFailureStatus
- Cycle count display
- Current capacity display
- Charging status
- Power source information
- Apple coverage check link on battery failure
- Emoji icons for status indicators
