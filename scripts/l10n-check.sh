#!/bin/sh
# 画面の言葉の訳の抜けを確かめる（Pin シリーズの決まり 16 の節）。
# swift build でコンパイラが書き出す「訳す対象の文字の一覧」（*.stringsdata）と翻訳表を比べる。
# 言葉を足したり変えたりしたら、これを流してから終える。
#
# 使い方: scripts/l10n-check.sh
set -eu
cd "$(dirname "$0")/.."

swift build >/dev/null
objects=$(find .build -path "*/FeedbackKit-t.build/Objects-normal/*" -name "*.stringsdata" -newer Package.swift -print 2>/dev/null | head -1 | xargs -I{} dirname {})
if [ -z "$objects" ]; then
    objects=$(find .build -path "*/FeedbackKit-t.build/Objects-normal/*" -name "*.stringsdata" -print | head -1 | xargs -I{} dirname {})
fi
if [ -z "$objects" ]; then
    echo "訳す対象の文字の一覧（*.stringsdata）が見つかりません。" >&2
    exit 2
fi
swift scripts/check-localizations.swift "$objects" Sources/FeedbackKit/Resources/Localizable.xcstrings
