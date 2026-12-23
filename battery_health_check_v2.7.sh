#!/bin/bash
#
# battery_health_check_v2.7.sh
#
# Author:   Ellie Romero (https://github.com/SudoSunshine)
# Version:  2.7
# Updated:  2026-12-21
#
# Shows battery health in a jamfHelper dialog: failure status, macOS condition,
# cycle count, charge and age. If macOS or the hardware reports that service is
# needed, it offers to open Apple's coverage check for the logged-in user.
#
# Run:      Jamf Pro Self Service policy (recommended), or:
#           sudo /path/to/battery_health_check_v2.7.sh
# Requires: macOS 13.0 or later, Jamf Pro agent, MacBook / MacBook Air / MacBook Pro
#
# Parameters (Jamf Pro script payload, all optional):
#   $4  jamfHelper path      Default: Jamf's jamfHelper.app
#   $5  Apple coverage URL   Must start with https://
#   $6  Battery icon path
#   $7  Coverage icon path
#
# Exit codes:
#   0  Success
#   1  jamfHelper not found, not executable, or outside /Library
#   2  No battery detected (desktop Mac)
#   3  Failed to collect battery data
#
# See CHANGELOG.md for version history.
################################################################################


# ============================================================================
# 1. Settings
# ============================================================================
readonly EXIT_SUCCESS=0
readonly EXIT_JAMFHELPER_NOT_FOUND=1
readonly EXIT_NO_BATTERY=2
readonly EXIT_DATA_COLLECTION_ERROR=3

# Apple's battery manufacture date encoding:
#   date_value = (year - 1980) * 512 + month * 32 + day
# Example: June 15, 2020 = (2020-1980)*512 + 6*32 + 15 = 20,687
readonly APPLE_DATE_BASE_YEAR=1980
readonly APPLE_DATE_YEAR_MULTIPLIER=512
readonly APPLE_DATE_MONTH_MULTIPLIER=32
readonly DAYS_PER_YEAR=365.25      # Used by awk in calculate_battery_age
readonly SECONDS_PER_DAY=86400

readonly ICON_SUCCESS="✓"
readonly ICON_FAILURE="✗"
readonly ICON_WARNING="⚠"
readonly ICON_NEUTRAL="•"

readonly WINDOW_TYPE="utility"
readonly DIALOG_TITLE="Battery Health Check"


jamfHelper="${4:-/Library/Application Support/JAMF/bin/jamfHelper.app/Contents/MacOS/jamfHelper}"
coverageURL="${5:-https://checkcoverage.apple.com/?locale=en_US}"
batteryIcon="${6:-/System/Library/CoreServices/Batteries.app/Contents/Resources/AppIcon.icns}"
coverageIcon="${7:-/System/Library/CoreServices/Coverage Details.app/Contents/Resources/AppIcon.icns}"

readonly ALERT_ICON="/System/Library/CoreServices/CoreTypes.bundle/Contents/Resources/AlertNoteIcon.icns"


batteryDataRaw=""

failureStatus=""
failureResult=""
batteryCondition=""
conditionIcon=""
needsService=""
cycleCount=""
currentCapacity=""
chargePercent=""
designCycleCount=""
mfgDate=""
batteryAge=""
chargingStatus=""
powerSource=""

message=""


# ============================================================================
# 2. Helpers
# ============================================================================
# 2.1 show_dialog: show a jamfHelper dialog. Returns the button through the exit status, not stdout.
# Args: title, description, icon, button1, [button2], [default button].
# Button 1 returns 0, button 2 (Cancel) returns non-zero. Do not capture it with $( ):
# that captures stdout, which is always empty.
show_dialog() {
    local title="$1"
    local description="$2"
    local icon="$3"
    local button1="$4"
    local button2="${5:-}"
    local defaultButton="${6:-1}"

    local cmd=("$jamfHelper" -windowType "$WINDOW_TYPE" -title "$title" -description "$description" -icon "$icon")

    [[ -n "$button1" ]] && cmd+=(-button1 "$button1")
    [[ -n "$button2" ]] && cmd+=(-button2 "$button2" -cancelButton 2)
    [[ -n "$defaultButton" ]] && cmd+=(-defaultButton "$defaultButton")

    "${cmd[@]}"
}

# 2.2 resolve_icon: print the first candidate icon that exists on disk. Args: .icns paths, in
#     priority order.
# Returns 1 and prints nothing if none of them exists.
resolve_icon() {
    local candidate
    for candidate in "$@"; do
        if [[ -f "$candidate" ]]; then
            printf '%s' "$candidate"
            return 0
        fi
    done
    return 1
}

# 2.3 ioreg_value: print one value from the cached ioreg data. Args: key name, for example
#     CycleCount.
# Reads the top-level line first, then the BatteryData blob (keys that exist only there on Apple silicon).
# Do not use awk '{print $3}': ioreg puts a tree guide in front of each property.
ioreg_value() {
    local key="$1" value
    value=$(echo "$batteryDataRaw" \
        | grep -v "BatteryData" \
        | grep -F "\"$key\" = " \
        | head -1 \
        | sed 's/.*= //; s/"//g; s/[[:space:]]*$//')
    if [[ -z "$value" ]]; then
        value=$(echo "$batteryDataRaw" \
            | grep "BatteryData" \
            | grep -oE "\"$key\"=[^,}]*" \
            | head -1 \
            | sed 's/.*=//')
    fi
    echo "$value"
}

# 2.4 open_for_console_user: open a URL in the logged-in user's session. Args: URL. Returns 1 if no
#     user is logged in.
# Policies run as root, so a plain open would not reach the user's desktop.
open_for_console_user() {
    local url="$1"
    local consoleUser
    local consoleUID

    consoleUser=$(stat -f%Su /dev/console 2>/dev/null)
    if [[ -z "$consoleUser" || "$consoleUser" == "root" || "$consoleUser" == "loginwindow" ]]; then
        echo "Warning: no user is logged in, coverage page not opened." >&2
        return 1
    fi

    consoleUID=$(id -u "$consoleUser" 2>/dev/null)
    if [[ -z "$consoleUID" ]]; then
        echo "Warning: could not find UID for $consoleUser, coverage page not opened." >&2
        return 1
    fi

    launchctl asuser "$consoleUID" open "$url"
}


# ============================================================================
# 3. Checks
# ============================================================================
# 3.1 check_jamfhelper: exit 1 unless jamfHelper is an executable file under /Library.
# Runs as root, so only Jamf's install area is accepted.
check_jamfhelper() {
    # Runs as root, so only accept a binary under /Library/ (Jamf's install area)
    if [[ "$jamfHelper" != /Library/* || ! -f "$jamfHelper" || ! -x "$jamfHelper" ]]; then
        echo "Error: jamfHelper missing, not executable, or outside /Library at $jamfHelper" >&2
        exit "$EXIT_JAMFHELPER_NOT_FOUND"
    fi
}

# 3.2 validate_parameters: replace bad parameter values with defaults. Icons fall back if missing;
#     the coverage URL must start with https://.
# The coverage icon uses the first candidate that exists, because Coverage Details.app is absent on newer macOS.
validate_parameters() {
    local defaultBatteryIcon="/System/Library/CoreServices/Batteries.app/Contents/Resources/AppIcon.icns"
    local defaultCoverageURL="https://checkcoverage.apple.com/?locale=en_US"

    # Check whether the icon variables point to existing files.
    # Both are already resolved from script parameters at the top of the script.
    # If a custom path was supplied but does not exist, fall back to the default.
    if [[ ! -f "$batteryIcon" ]]; then
        echo "Warning: Battery icon not found at $batteryIcon, using default." >&2
        batteryIcon="$defaultBatteryIcon"
    fi

    # Coverage icon: "Coverage Details.app" is absent on newer macOS, so a
    # single hardcoded default is not reliable. Resolve the first icon that
    # exists from an ordered candidate list. A $7 override (already in
    # coverageIcon) wins when it exists on disk. Reorder candidates to taste.
    local resolvedCoverageIcon
    resolvedCoverageIcon=$(resolve_icon \
        "$coverageIcon" \
        "/System/Library/CoreServices/Apple Diagnostics.app/Contents/Resources/AppIcon.icns" \
        "/System/Library/CoreServices/CoreTypes.bundle/Contents/Resources/ToolbarCustomizeIcon.icns")

    if [[ -n "$resolvedCoverageIcon" ]]; then
        coverageIcon="$resolvedCoverageIcon"
    else
        echo "Warning: No coverage icon candidate found, using alert icon." >&2
        coverageIcon="$ALERT_ICON"
    fi

    if [[ "$coverageURL" != https://* ]]; then
        echo "Warning: coverageURL does not begin with https://, using default." >&2
        coverageURL="$defaultCoverageURL"
    fi
}

# 3.3 check_battery_exists: exit 2 if the Mac has no battery.
# Reads the battery node from the full ioreg tree. The scoped query omits the BatteryData blob.
check_battery_exists() {
    # Full tree, cut to the battery node: the scoped -c query omits the BatteryData blob
    batteryDataRaw=$(ioreg -l -w0 2>/dev/null \
        | awk '/<class AppleSmartBattery,/{f=1} f && /^ *\+-o/ && !/AppleSmartBattery/{f=0} f')

    if [[ -z "$batteryDataRaw" ]]; then
        show_dialog \
            "$DIALOG_TITLE" \
            "Battery health check cannot be performed on this Mac.

This device does not have a battery (Mac mini, Mac Studio, iMac, Mac Pro, Virtual Machine), or the system does not recognize the battery.

This tool is designed for Laptops only." \
            "$ALERT_ICON" \
            "OK"

        exit "$EXIT_NO_BATTERY"
    fi
}

# ============================================================================
# 4. Collection
# ============================================================================
# 4.1 collect_battery_info: read the failure status, macOS condition, cycle counts and capacity.
#     Exit 3 if critical data is missing.
# Service is needed if macOS reports a service condition or the hardware reports a permanent failure.
collect_battery_info() {
    # Parse battery failure status
    failureStatus=$(ioreg_value "PermanentFailureStatus")

    case "$failureStatus" in
        "1") failureResult="Battery Failure Detected $ICON_FAILURE" ;;
        "0") failureResult="No Failure Detected $ICON_SUCCESS" ;;
        *)   failureResult="Status Unknown $ICON_WARNING" ;;
    esac

    # Get battery condition from system_profiler.
    # macOS 13+ reports "Normal" or "Service Recommended". Older Macs may report
    # legacy strings (Replace Soon, Replace Now, Service Battery).
    # Fallback is "Unknown" rather than "Normal" to avoid false reassurance
    # when system_profiler returns nothing.
    batteryCondition=$(system_profiler SPPowerDataType 2>/dev/null | grep "Condition" | awk -F': ' '{print $2}' | xargs)
    batteryCondition="${batteryCondition:-Unknown}"

    # Condition drives the service verdict. macOS condition is primary; a
    # permanent hardware failure is a secondary trigger handled below.
    case "$batteryCondition" in
        "Normal")
            conditionIcon="$ICON_SUCCESS"
            needsService="false"
            ;;
        "Service Recommended"|"Replace Soon"|"Replace Now"|"Service Battery")
            conditionIcon="$ICON_WARNING"
            needsService="true"
            ;;
        *)
            conditionIcon="$ICON_NEUTRAL"
            needsService="false"
            ;;
    esac

    # A permanent hardware failure warrants service regardless of the condition
    # string, and is more severe than capacity wear.
    if [[ "$failureStatus" == "1" ]]; then
        conditionIcon="$ICON_FAILURE"
        needsService="true"
    fi

    # Parse battery metrics from cached ioreg data (see ioreg_value)
    cycleCount=$(ioreg_value "CycleCount")
    currentCapacity=$(ioreg_value "CurrentCapacity")
    designCycleCount=$(ioreg_value "DesignCycleCount9C")
    mfgDate=$(ioreg_value "ManufactureDate")

    calculate_battery_age
    calculate_charge_percent

    # Validate critical data before continuing
    if [[ -z "$cycleCount" || -z "$currentCapacity" ]]; then
        echo "Error: Failed to collect critical battery data" >&2

        show_dialog \
            "Data Collection Error" \
            "Unable to retrieve battery information from the system.

This may indicate a hardware or system issue.

Please restart your Mac and try again. If the problem persists, contact IT support." \
            "$ALERT_ICON" \
            "OK"

        exit "$EXIT_DATA_COLLECTION_ERROR"
    fi
}

# 4.2 calculate_battery_age: set batteryAge from the manufacture date. Skips invalid dates and dates
#     in the future.
# Apple's encoding: (year - 1980) * 512 + month * 32 + day.
calculate_battery_age() {
    batteryAge=""

    if [[ -z "$mfgDate" || ! "$mfgDate" =~ ^[0-9]+$ ]]; then
        return
    fi

    local year=$(( (mfgDate / APPLE_DATE_YEAR_MULTIPLIER) + APPLE_DATE_BASE_YEAR ))
    local month=$(( (mfgDate % APPLE_DATE_YEAR_MULTIPLIER) / APPLE_DATE_MONTH_MULTIPLIER ))
    local day=$(( mfgDate % APPLE_DATE_MONTH_MULTIPLIER ))

    if [[ $year -lt $APPLE_DATE_BASE_YEAR || $year -gt 2100 ]]; then return; fi
    if [[ $month -lt 1 || $month -gt 12 ]]; then return; fi
    if [[ $day -lt 1 || $day -gt 31 ]]; then return; fi

    local mfgDateFormatted
    mfgDateFormatted=$(printf "%04d-%02d-%02d" "$year" "$month" "$day")

    local currentDate
    currentDate=$(date +%s)

    local mfgDateSeconds
    mfgDateSeconds=$(date -j -f "%Y-%m-%d" "$mfgDateFormatted" +%s 2>/dev/null)

    # Skip future dates (clock skew) so the age never shows as negative
    if [[ -n "$mfgDateSeconds" && "$currentDate" -ge "$mfgDateSeconds" ]]; then
        local ageInDays=$(( (currentDate - mfgDateSeconds) / SECONDS_PER_DAY ))
        # awk instead of bc: bc drops the leading zero, so a battery under one
        # year old would show ".4 years".
        local ageInYears
        ageInYears=$(awk -v d="$ageInDays" -v y="$DAYS_PER_YEAR" 'BEGIN { printf "%.1f", d / y }')
        batteryAge="Battery Age: ${ageInYears} years"
    fi
}

# 4.3 calculate_charge_percent: set chargePercent from current and max capacity. Falls back to pmset
#     if they are missing.
# Intel reports mAh, so the percentage is computed. Apple silicon reports MaxCapacity = 100.
calculate_charge_percent() {
    chargePercent=""

    local maxCapacity
    maxCapacity=$(ioreg_value "MaxCapacity")

    if [[ "$currentCapacity" =~ ^[0-9]+$ && "$maxCapacity" =~ ^[0-9]+$ && "$maxCapacity" -gt 0 ]]; then
        chargePercent=$(( currentCapacity * 100 / maxCapacity ))
        # Calibration can report current above max; never show more than 100%
        (( chargePercent > 100 )) && chargePercent=100
    else
        chargePercent=$(pmset -g batt 2>/dev/null | grep -Eo '[0-9]+%' | head -1 | tr -d '%')
    fi
}

# 4.4 collect_power_info: set powerSource and chargingStatus from pmset.
# Matches keywords, because pmset field positions are not the same on every macOS version.
collect_power_info() {
    local pmsetDataRaw
    pmsetDataRaw=$(pmset -g batt 2>/dev/null)

    # Extract power source keyword from first line
    if echo "$pmsetDataRaw" | grep -q "AC Power"; then
        powerSource="AC Power"
    elif echo "$pmsetDataRaw" | grep -q "Battery Power"; then
        powerSource="Battery Power"
    elif echo "$pmsetDataRaw" | grep -q "UPS Power"; then
        powerSource="UPS Power"
    else
        powerSource="Unknown"
    fi

    # Extract charging status from battery status line (second line)
    chargingStatus=$(echo "$pmsetDataRaw" | grep "InternalBattery" | awk -F'; ' '{print $2}' | xargs)
    chargingStatus="${chargingStatus:-Unknown}"
}

# ============================================================================
# 5. Output
# ============================================================================
# 5.1 build_message: build the dialog text in the message variable.
# Leaves out the 'of <limit>' cycle count when DesignCycleCount9C is missing (Apple silicon).
build_message() {
    local chargeText="Unknown"
    if [[ -n "$chargePercent" ]]; then
        chargeText="$chargePercent%"
    fi

    message="$failureResult
Health Status: $batteryCondition $conditionIcon
"

    if [[ -n "$batteryAge" ]]; then
        message+="$batteryAge
"
    fi

    # DesignCycleCount9C is absent on some Macs (e.g. Apple silicon), so omit
    # the "of <limit>" suffix when it is empty.
    if [[ -n "$designCycleCount" ]]; then
        message+="Cycle Count: $cycleCount of $designCycleCount
"
    else
        message+="Cycle Count: $cycleCount
"
    fi

    message+="Current Charge: $chargeText
Power: $powerSource ($chargingStatus)"

    # Caution when the permanent-failure bit could not be read (unknown status)
    if [[ "$failureStatus" != "0" && "$failureStatus" != "1" ]]; then
        message+="

Battery failure status could not be determined. Contact IT support if you have concerns."
    fi
}

# 5.2 display_results: show the dialog. Offers the coverage check when service is needed.
# Uses the alert icon when the failure status could not be read.
display_results() {
    if [[ "$needsService" == "true" ]]; then
        # Test the dialog's exit status directly. Button 1 (Check Coverage)
        # returns 0. Button 2 (Close) returns non-zero.
        if show_dialog \
            "$DIALOG_TITLE" \
            "$message" \
            "$coverageIcon" \
            "Check Coverage" \
            "Close" \
            1; then
            open_for_console_user "$coverageURL"
        fi

    else
        # No service needed. Use the alert icon when the failure bit was
        # unreadable so the caution text is visually reinforced.
        local infoIcon="$batteryIcon"
        if [[ "$failureStatus" != "0" && "$failureStatus" != "1" ]]; then
            infoIcon="$ALERT_ICON"
        fi

        show_dialog \
            "$DIALOG_TITLE" \
            "$message" \
            "$infoIcon" \
            "OK"
    fi
}


# ============================================================================
# 6. Main
# ============================================================================
# 6.1 main: run the checks, collection, message and display steps in order.
main() {
    check_jamfhelper
    validate_parameters
    check_battery_exists
    collect_battery_info
    collect_power_info
    build_message
    display_results
}

# Run only when executed directly, so tests can source the functions
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    main
    exit "$EXIT_SUCCESS"
fi
