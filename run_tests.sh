#!/bin/sh
# Imports the project (refreshes class_name cache) then runs the headless tests.
cd "$(dirname "$0")"
/opt/godot/godot --headless --path . --import >/dev/null 2>&1
exec /opt/godot/godot --headless --path . --script res://tests/run_tests.gd -- "$@"
