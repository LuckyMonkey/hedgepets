#!/bin/sh
# The addon on its own: copy addons/tat4d and its checks into an empty project with no game in it, and run them there.
# If the addon leaned on anything of the game's (a script, a class, an autoload), this is where it would fail.
#   GODOT=godot tools/checks/tat4d_standalone_check.sh      (from the top of the repository)
set -eu
godot=${GODOT:-godot}
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/addons" "$tmp/tools/checks"
cp -r addons/tat4d "$tmp/addons/"
cp tools/checks/tat4d_check.gd tools/checks/tat4d_phase_a_check.gd tools/checks/tat4d_poly_check.gd tools/checks/tat4d_poly_view_check.gd tools/checks/tat4d_walk_check.gd "$tmp/tools/checks/"
# a screen like a phone held upright, stretched as a host would: without one a headless run has a window too small for the view
printf 'config_version=5\n\n[application]\n\nconfig/name="tat4d sandbox"\n\n[display]\n\nwindow/size/viewport_width=1080\nwindow/size/viewport_height=1920\nwindow/stretch/mode="canvas_items"\n' > "$tmp/project.godot"
"$godot" --headless --audio-driver Dummy --path "$tmp" --import > "$tmp/import.log" 2>&1 || { cat "$tmp/import.log"; echo 'FAIL tat4d standalone: the empty project did not import'; exit 1; }
"$godot" --headless --audio-driver Dummy --path "$tmp" --script tools/checks/tat4d_check.gd
"$godot" --headless --audio-driver Dummy --path "$tmp" --script tools/checks/tat4d_phase_a_check.gd --fixed-fps 60
"$godot" --headless --audio-driver Dummy --path "$tmp" --script tools/checks/tat4d_poly_check.gd
"$godot" --headless --audio-driver Dummy --path "$tmp" --script tools/checks/tat4d_poly_view_check.gd --fixed-fps 60
"$godot" --headless --audio-driver Dummy --path "$tmp" --script tools/checks/tat4d_walk_check.gd --fixed-fps 60
echo "PASS tat4d standalone ($(find "$tmp" -name '*.gd' | wc -l) scripts, none of the game's)"
