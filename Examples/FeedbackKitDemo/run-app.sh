#!/bin/sh
# 見本のアプリを、日本語と英語に対応した .app の形にして開く
# （macOS は、アプリが対応している言語を .app の中の言語のフォルダで数えるため）。
# フォームの言語はアプリの言語に合わせて決まるので、英語の画面は次のように開く:
#   Examples/FeedbackKitDemo/run-app.sh -AppleLanguages "(en)"
# 送り先は FEEDBACK_KIT_ENDPOINT（ないときは手元の中継 http://localhost:8787）
set -eu
cd "$(dirname "$0")"

swift build
bin="$(swift build --show-bin-path)"
app=".build/FeedbackKitDemo.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources/ja.lproj" "$app/Contents/Resources/en.lproj"
cp Info.plist "$app/Contents/Info.plist"
cp "$bin/FeedbackKitDemo" "$app/Contents/MacOS/FeedbackKitDemo"
# 部品の訳の表（FeedbackKit_FeedbackKit.bundle）も .app の中に写す
ditto "$bin/FeedbackKit_FeedbackKit.bundle" "$app/Contents/Resources/FeedbackKit_FeedbackKit.bundle"

exec "$app/Contents/MacOS/FeedbackKitDemo" "$@"
