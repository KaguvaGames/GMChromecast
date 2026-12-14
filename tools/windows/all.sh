#!/bin/bash
# From the laptop: copies the repository to the Windows PC (C:\gmx\gmchromecast\GMChromecast), builds GMChromecast.dll, builds the demo, runs the
# autotest in the logged-in desktop session, and brings GMChromecast.dll and the results (<out folder>) back.
#     bash tools/windows/all.sh <out folder> [-SkipNative]
set -e
OUT="${1:?out folder}"; mkdir -p "$OUT"
cd "$(dirname "$0")/../../.."
q() { grep -v "post-quantum\|store now\|server may need" || true; }
ssh windowspc 'cmd /c "if not exist C:\gmx\gmchromecast mkdir C:\gmx\gmchromecast"' 2>&1 | q
ssh windowspc 'cmd /c "rmdir /s /q C:\gmx\gmchromecast\GMChromecast\source\GMChromecast_gml\objects C:\gmx\gmchromecast\GMChromecast\source\GMChromecast_gml\rooms"' > /dev/null 2>&1 || true
tar cf - --exclude=.git --exclude=out --exclude=cast_ios --exclude='*.dylib' --exclude='*.so' GMChromecast | ssh windowspc 'cd C:\gmx\gmchromecast && tar xf -' 2>&1 | q
PS='powershell -NoProfile -ExecutionPolicy Bypass -File C:\gmx\gmchromecast\GMChromecast\tools\windows'
if [ "$2" != "-SkipNative" ]; then
    ssh windowspc "$PS\\build.ps1" 2>&1 | q
    scp -q windowspc:C:/gmx/gmchromecast/GMChromecast/source/GMChromecast_gml/extensions/GMChromecast/GMChromecast.dll GMChromecast/source/GMChromecast_gml/extensions/GMChromecast/ 2>&1 | q
fi
ssh windowspc "$PS\\task.ps1" 2>&1 | q
scp -q "windowspc:C:/gmx/gmchromecast/work/out/*" "$OUT/" 2>&1 | q
