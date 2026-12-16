#!/bin/bash
set -euo pipefail

# 第一个输入是脚本本身，其余清单与输出资源包按顺序对应。
for ((i = 0; i < SCRIPT_OUTPUT_FILE_COUNT; i++)); do
    input="SCRIPT_INPUT_FILE_$((i + 1))"
    output="SCRIPT_OUTPUT_FILE_$i"
    manifest="${!input}"
    bundle="${!output}"
    sdk=$(basename "$bundle" _Privacy.bundle)

    mkdir -p "$bundle"
    cp "$manifest" "$bundle/PrivacyInfo.xcprivacy"

    info="$bundle/Info.plist"
    plutil -create binary1 "$info"
    plutil -insert CFBundleIdentifier -string "$PRODUCT_BUNDLE_IDENTIFIER.privacy.$sdk" "$info"
    plutil -insert CFBundleName -string "${sdk}_Privacy" "$info"
    plutil -insert CFBundlePackageType -string BNDL "$info"
done
