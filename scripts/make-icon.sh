#!/usr/bin/env bash
# Redraws the app icon from the shapes in Shared/DesignSystem.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build
swiftc -swift-version 6 -parse-as-library -module-name KidGuardCore -emit-module -emit-library -static \
  -o .build/libKidGuardCore.a -emit-module-path .build/KidGuardCore.swiftmodule $(find KidGuardCore/Sources -name '*.swift')
swiftc -swift-version 6 -parse-as-library -I .build -L .build -lKidGuardCore -o .build/render-icon \
  scripts/render-icon.swift Shared/DesignSystem/{Theme,ShieldMark,Mascot}.swift
.build/render-icon
