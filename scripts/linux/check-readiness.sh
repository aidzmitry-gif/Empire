#!/usr/bin/env bash
set -u

required_free_gib="${1:-200}"
failed=0

check_command() {
  if command -v "$1" >/dev/null 2>&1; then
    printf 'PASS command %-10s %s\n' "$1" "$(command -v "$1")"
  else
    printf 'FAIL command %-10s not found\n' "$1"
    failed=1
  fi
}

printf 'Host: %s\n' "$(hostname)"
printf 'Kernel: %s\n' "$(uname -sr)"
printf 'Memory GiB: %s\n' "$(awk '/MemTotal/ {printf "%.1f", $2/1024/1024}' /proc/meminfo)"
free_gib="$(df -Pk / | awk 'NR==2 {printf "%d", $4/1024/1024}')"
printf 'Root free GiB: %s (required %s)\n' "$free_gib" "$required_free_gib"
if [ "$free_gib" -lt "$required_free_gib" ]; then failed=1; fi

check_command git
check_command node
check_command pnpm
check_command python3

if command -v graphify >/dev/null 2>&1 || command -v uv >/dev/null 2>&1; then
  printf 'PASS Graphify runtime is discoverable\n'
else
  printf 'WARN Graphify/uv not found\n'
fi

exit "$failed"
