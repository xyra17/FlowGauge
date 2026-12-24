#!/bin/bash
set -eu
cd "$(dirname "$0")"
mkdir -p .build/FlowGauge.iconset
d=".build/流量表.app"
mkdir -p "$d/Contents/MacOS" "$d/Contents/Resources"
cp Info.plist "$d/Contents/"
clang -O2 -c Counters.c -o .build/Counters.o
swiftc ${SWIFT_FLAGS:-} -swift-version 5 -O -whole-module-optimization Core.swift MenuGauge.swift Monitor.swift Dashboard.swift Screenshot.swift main.swift .build/Counters.o -o "$d/Contents/MacOS/FlowGauge"
swift Icon.swift .build/FlowGauge.iconset
iconutil -c icns .build/FlowGauge.iconset -o "$d/Contents/Resources/FlowGauge.icns"
codesign --force --sign - --identifier local.admin.flowgauge "$d"
codesign --verify --strict "$d"

# Publish only a verified bundle, leaving the adjacent data directory alone.
target="../流量表.app"
if [[ -e "$target" ]]; then
    if pgrep -x FlowGauge >/dev/null; then
        echo "流量表正在运行，请退出后再运行构建脚本。" >&2
        exit 1
    fi
    mkdir -p ../.备份
    previous="$(mktemp -d ../.备份/构建.XXXXXX)"
    mv "$target" "$previous/原应用.bundle"
    if ! mv "$d" "$target"; then
        mv "$previous/原应用.bundle" "$target"
        exit 1
    fi
else
    mv "$d" "$target"
fi
codesign --verify --strict "$target"
