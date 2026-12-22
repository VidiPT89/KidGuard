#!/usr/bin/env bash
# Makes the app icon and the in-app logo from docs/icon-source.png.
# Pass a new picture of the icon on a plain background to cut it out first.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build
swiftc -swift-version 6 -o .build/render-icon scripts/render-icon.swift
.build/render-icon "$@"
python3 scripts/strip-png.py docs/icon-source.png docs/icon.png Shared/Resources/Assets.xcassets/AppIcon.appiconset/*.png Shared/Resources/Assets.xcassets/Logo.imageset/logo.png
