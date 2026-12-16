#!/bin/bash
# 이 맥에 쌓인 NovelEditor 충돌 보고서(.ips)를 build/logs/crash/로 모은다. 밖으로 보내지 않는다.
#   Scripts/crash-reports.sh        최근 7일
#   Scripts/crash-reports.sh 1      최근 1일
# 시험용 앱(xctest 안)이 죽은 것도 같은 이름으로 남아 함께 모인다. 원본은 그대로 둔다.
set -euo pipefail
source "$(dirname "$0")/lib.sh"
days="${1:-7}"
out="$LOGS/crash"
mkdir -p "$out"
found=0
for dir in "$HOME/Library/Logs/DiagnosticReports" "$HOME/Library/Logs/DiagnosticReports/Retired"; do
  [ -d "$dir" ] || continue
  while IFS= read -r -d '' file; do
    cp -p "$file" "$out/"
    found=$((found + 1))
  done < <(find "$dir" -maxdepth 1 -type f \( -name 'NovelEditor*' -o -name 'xctest*' \) -mtime "-$days" -print0)
done
if [ "$found" -eq 0 ]; then
  echo "✓ 최근 ${days}일 충돌 보고서 없음"
else
  echo "✗ 충돌 보고서 ${found}개 → build/logs/crash/ (버그 카드 증거 칸에 적기, docs/bugs.md)"
  ls -t "$out" | head -5 | sed 's/^/  /'
fi
