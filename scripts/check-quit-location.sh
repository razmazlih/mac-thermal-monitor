#!/bin/bash
# Keep the one-click quit action out of the menu-bar popover.
set -eu
cd "$(dirname "$0")/../Sources/MacThermalMonitor"
grep -q 'NSApp.terminate' MonitorSettings.swift
grep -q 'accessibilityIdentifier("quitMonitor")' MonitorSettings.swift
if grep -nE 'terminate\(|quitMonitor' DashboardView.swift MontereyMenuController.swift MacThermalMonitorApp.swift; then
    echo "Quit belongs in Settings only" >&2
    exit 1
fi
