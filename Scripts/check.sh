#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

plutil -lint Resources/Info.plist Sources/Ampause/Resources/*.lproj/*.strings
xcrun swift-format lint --strict --recursive Package.swift Sources Tests Scripts
python3 Scripts/check_public.py
python3 Scripts/check_docs.py
swift test
