#!/bin/bash
# Runs extgen on the Mac mini (~/tools/extgen) and copies the generated files back:  bash tools/extgen_on_mac.sh
# Then: perl tools/patch_extcore_web.pl (extgen's ExtensionCore on the web) and python tools/make_ext_yy.py (files, options).
set -e
cd "$(dirname "$0")/.."
E=source/GMHealth_gml/extensions/GMHealth; W='~/gmx/gmhealth_gen'
S="ssh -o BatchMode=yes ${MAC_HOST:-macmini}"
tar cf - --exclude=out source/GMHealth_gml docs 2>/dev/null | $S "rm -rf $W && mkdir -p $W && cd $W && tar xf - 2>/dev/null; cd $W/$E/source && ~/tools/extgen/extgen --config config.json 2>&1 | tail -8"
$S "cd $W && tar cf - $E/source $E/AndroidSource $E/GMHealth.yy $E/injections source/GMHealth_gml/scripts/GMHealth_API source/GMHealth_gml/scripts/ExtensionCore_api docs/extgen_docs.js 2>/dev/null; rm -rf $W" | tar xmf -
perl tools/patch_extcore_web.pl source/GMHealth_gml/scripts/ExtensionCore_api/ExtensionCore_api.gml
python tools/make_ext_yy.py
