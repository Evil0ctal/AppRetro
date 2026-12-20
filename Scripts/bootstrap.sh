#!/usr/bin/env bash
# Bootstrap: install xcodegen (if missing) and generate AppRetro.xcodeproj
# from project.yml.
set -euo pipefail

cd "$(dirname "$0")/.."

if ! command -v xcodegen >/dev/null 2>&1; then
    echo "xcodegen not found — installing with Homebrew…"
    if ! command -v brew >/dev/null 2>&1; then
        echo "Homebrew is required to install xcodegen. See https://brew.sh/"
        exit 1
    fi
    brew install xcodegen
fi

echo "Generating Xcode project from project.yml…"
xcodegen generate

echo "Done. Open AppRetro.xcodeproj in Xcode to build."
