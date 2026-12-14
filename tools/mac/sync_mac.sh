#!/bin/bash
# Copies the repository to the Mac mini (~/Github/GMChromecast), without build output and Google's libraries.
set -e
cd "$(dirname "$0")/../../.."
tar --exclude=.git --exclude=out --exclude=cast_ios -cf - GMChromecast | ssh macmini "cd ~/Github && rm -rf GMChromecast/source/GMChromecast_gml/objects GMChromecast/source/GMChromecast_gml/rooms && tar xf -" 2>&1 | grep -v "post-quantum\|store now\|server may need" || true
