#!/bin/bash
# Runs extgen for GMChromecast on the Mac mini (extgen lives there: ~/tools/extgen/extgen) and copies the generated
# Usage (from the laptop, Git Bash): bash tools/extgen_on_mac.sh
set -e
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PARENT="$(dirname "$ROOT")"
N=GMChromecast
EXT=$N/source/${N}_gml/extensions/$N
(cd "$PARENT" && tar --exclude=.git --exclude=out --exclude=build --exclude=cast_ios -cf - $N) | ssh macmini "cd ~/Github && rm -rf $N.new && mkdir $N.new && tar xf - -C $N.new && rm -rf $N && mv $N.new/$N $N && rmdir $N.new && cd $EXT/source && ~/tools/extgen/extgen --config config.json 2>&1 | tail -3"
ssh macmini "cd ~/Github && tar -cf - $EXT/source/code_gen $EXT/source/CMakePresets.json $EXT/source/CMakeLists.txt $EXT/source/cmake $EXT/source/extgen.schema.json $EXT/$N.yy $EXT/AndroidSource/Java/code_gen $EXT/injections $N/source/${N}_gml/scripts/${N}_API $N/source/${N}_gml/scripts/ExtensionCore_api $N/docs/extgen_docs.js \$(cd ~/Github && ls -d $EXT/source/src/* $EXT/AndroidSource/Java/$N.java 2>/dev/null | tr '\n' ' ')" > /tmp/gmchromecast_gen.tar
# scaffolded files (src/, Java) are ours: only take them when we don't have them yet
(cd "$PARENT" && tar --skip-old-files -xmf /tmp/gmchromecast_gen.tar 2>/dev/null || tar -xkmf /tmp/gmchromecast_gen.tar 2>/dev/null; true)
(cd "$PARENT" && tar -xmf /tmp/gmchromecast_gen.tar --exclude="$EXT/source/src" --exclude="$EXT/AndroidSource/Java/$N.java")
[ -f "$ROOT/tools/sync_yy.py" ] && python "$ROOT/tools/sync_yy.py"
echo "generated files copied back"
