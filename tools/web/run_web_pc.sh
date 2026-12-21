#!/bin/bash
# Builds the demo for HTML5 on the Windows PC and runs the self-test in an Edge there. Leaves the pictures and the console here.
#     bash tools/web/run_web_pc.sh <output folder>
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"; O="${1:-$ROOT/_work/web}"; PORT=$((20000 + RANDOM % 10000)); DP=$((PORT + 10000)); W='C:\gmhealth_test\web'
PS="powershell -NoProfile -ExecutionPolicy Bypass"
rm -rf "$O"; mkdir -p "$O"
ssh windowspc "(if exist $W rmdir /s /q $W) & mkdir $W\\src" >/dev/null 2>&1
tar cf - -C "$ROOT/source" --exclude=out --exclude=third_party --exclude='*.zip' GMHealth_gml | ssh windowspc "cd /d $W\\src && tar xmf -" 2>/dev/null
scp -q "$ROOT/tools/windows/gh_edge.ps1" "$ROOT/tools/windows/gh_serve.ps1" "$ROOT/../GameNetworkingSockets/tools/html5_check/build_html5.ps1" windowspc:C:/gmhealth_test/ 2>/dev/null
ssh windowspc "$PS -File C:\\gmhealth_test\\build_html5.ps1 -Project $W\\src\\GMHealth_gml\\GMHealth.yyp -Out $W & mkdir $W\\site & cd /d $W\\site & tar xf ..\\out\\game.zip & dir /b" 2>/dev/null
scp -q windowspc:C:/gmhealth_test/web/build.log "$O/" 2>/dev/null
ssh windowspc "$PS -File C:\\gmhealth_test\\gh_serve.ps1 -Root $W\\site -Port $PORT" > "$O/serve.log" 2>/dev/null </dev/null &
SERVER=$!
for _ in $(seq 60); do grep -q serving "$O/serve.log" && break; kill -0 $SERVER 2>/dev/null || { echo "the server did not start"; grep -i error "$O/build.log" | head; exit 1; }; sleep 0.5; done
ssh -o BatchMode=yes -L $DP:127.0.0.1:$DP windowspc "$PS -File C:\\gmhealth_test\\gh_edge.ps1 -Port $DP -Limit 400" > "$O/edge.log" 2>/dev/null </dev/null &
TUNNEL=$!
EDGE_PORT=$DP node "$ROOT/tools/web/gh_cdp.mjs" "http://localhost:$PORT/index.html?autotest=1" "$O" "$ROOT/tools/web/plan_autotest.json"
for _ in $(seq 30); do kill -0 $TUNNEL 2>/dev/null || break; sleep 1; done
ssh windowspc "$PS -Command \"try { Invoke-WebRequest -UseBasicParsing http://localhost:$PORT/__stop | Out-Null } catch { }\" & rmdir /s /q $W" >/dev/null 2>&1
kill $SERVER $TUNNEL 2>/dev/null
grep -E "\] (FAIL|start|done|checks)|\[exception\]|\[timeout\]|Unhandled|\[cdp-error\]" "$O/console.txt" | cut -c1-300
