#!/usr/bin/env bash
# Safely restart Plasma Shell across systemd and non-systemd (OpenRC/runit/s6) distros.
# SPDX-License-Identifier: MIT
set -euo pipefail

if command -v systemctl >/dev/null 2>&1 \
   && systemctl --user show-environment >/dev/null 2>&1 \
   && systemctl --user list-unit-files plasma-plasmashell.service 2>/dev/null | grep -q 'plasma-plasmashell.service'; then
  echo "==> Restarting Plasma via systemd user unit (plasma-plasmashell.service)"
  exec systemctl --user restart plasma-plasmashell.service
fi

echo "==> Non-systemd session detected; restarting plasmashell cleanly"
replace_args=()
if command -v kquitapp6 >/dev/null 2>&1; then
  kquitapp6 plasmashell >/dev/null 2>&1 || true
  sleep 1
else
  # Without kquitapp6, --replace instructs plasmashell to take over from the running instance.
  replace_args+=(--replace)
fi

if command -v kstart >/dev/null 2>&1; then
  exec kstart -- plasmashell "${replace_args[@]}"
elif command -v kstart6 >/dev/null 2>&1; then
  exec kstart6 -- plasmashell "${replace_args[@]}"
elif command -v setsid >/dev/null 2>&1; then
  setsid plasmashell "${replace_args[@]}" </dev/null >/dev/null 2>&1 &
  exit 0
else
  nohup plasmashell "${replace_args[@]}" </dev/null >/dev/null 2>&1 &
  exit 0
fi
