#!/bin/bash
# 生成供后续重签名使用的真机 Release 包。
set -euo pipefail

cd "$(dirname "$0")"
output="$PWD/build/Kethe-unsigned.ipa"
mkdir -p build
work="$(mktemp -d "$PWD/build/ipa.XXXXXX")"
trap 'rm -rf "$work"' EXIT

xcodebuild -quiet -project Kethe.xcodeproj -scheme Kethe \
  -configuration Release -destination 'generic/platform=iOS' \
  -derivedDataPath "$PWD/build/DerivedData" \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO build

mkdir "$work/Payload"
app="$work/Payload/Kethe.app"
ditto build/DerivedData/Build/Products/Release-iphoneos/Kethe.app "$app"

for bundle in "$app" "$app/PlugIns/KetheWidget.appex"; do
  executable="$(plutil -extract CFBundleExecutable raw "$bundle/Info.plist")"
  if [[ ! -x "$bundle/$executable" || -e "$bundle/_CodeSignature" || -e "$bundle/embedded.mobileprovision" ]] ||
     codesign -d "$bundle/$executable" 2>/dev/null; then
    echo "产物不完整或包含签名信息：$bundle" >&2
    exit 1
  fi
done

# 校验通过后再替换上次生成的 IPA。
(cd "$work" && zip -qry Kethe.ipa Payload)
unzip -tq "$work/Kethe.ipa"
mv -f "$work/Kethe.ipa" "$output"
echo "已生成无签名 IPA：$output"
