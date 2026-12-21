#!/bin/bash
# From the laptop: copies the project to the Windows PC, compiles it there with Igor and runs the self-test in its desktop session.
#     bash tools/windows/on_windowspc.sh [folder for the log and pictures]
cd "$(dirname "$0")/../.." || exit 1
OUT="$(realpath -m "${1:-_work/windows}")"; mkdir -p "$OUT"; SRC="${2:-source}"   # SRC: another folder that holds GMHealth_gml
W='C:\gmhealth_test'
ssh windowspc "(if exist $W\\GMHealth rmdir /s /q $W\\GMHealth) & mkdir $W\\GMHealth" >/dev/null 2>&1
tar cf - --exclude=out --exclude="*.zip" --transform "s,^GMHealth_gml,source/GMHealth_gml," tools/windows -C "$SRC" GMHealth_gml | ssh windowspc "cd /d $W\\GMHealth && tar xmf -"
ssh windowspc "powershell -NoProfile -ExecutionPolicy Bypass -File $W\\GMHealth\\tools\\windows\\gh_task.ps1 -Root $W\\GMHealth -Work $W\\work" | tee "$OUT/windows.txt" | grep -vE "^PASS" | head -60
scp -q "windowspc:C:/gmhealth_test/work/out/gmhealth_autotest_*" "$OUT/" 2>/dev/null
ls "$OUT"
