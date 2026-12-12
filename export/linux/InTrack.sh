#!/bin/sh
printf '\033c\033]0;%s\a' InTrack
base_path="$(dirname "$(realpath "$0")")"
"$base_path/InTrack.x86_64" "$@"
