#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p .build/Owl.iconset
printf 'static const char guardSource[] = {\n' >.build/Guard.inc
od -An -v -tu1 Sources/guard.pl | awk '{ for (i=1; i<=NF; i++) printf "%s,",$i; print "" }' >>.build/Guard.inc
printf '0};\n' >>.build/Guard.inc
compiler=(xcrun clang -mmacosx-version-min=13 -fobjc-arc -fblocks -framework Cocoa -framework IOKit -framework CoreGraphics)
flags=(-O2 -Wall -Wextra -I.build -ISources -framework ServiceManagement -framework QuartzCore)
if [[ "${1:-}" == test ]]; then
    "${compiler[@]}" "${flags[@]}" Sources/{Power,Art}.m Tests/Check.m -o .build/check
    .build/check
    /usr/bin/perl Tests/guard.t
    /bin/bash Tests/session.sh "${compiler[@]}" "${flags[@]}"
    exit
fi
"${compiler[@]}" "${flags[@]}" Sources/*.m -o .build/Owl
app=Owl.app/Contents
mkdir -p "$app"/{MacOS,Resources}
cp Info.plist "$app/"
cp LICENSE "$app/Resources/LICENSE"
cp .build/Owl "$app/MacOS/Owl.next"
mv -f "$app/MacOS/Owl.next" "$app/MacOS/Owl"
.build/Owl --make-icon
/usr/bin/iconutil -c icns .build/Owl.iconset -o "$app/Resources/Owl.icns"
/usr/bin/codesign -f -s - --identifier local.stephen.Owl Owl.app
/usr/bin/codesign -v --strict Owl.app
