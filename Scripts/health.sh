#!/bin/bash
# 일을 더 키워도 되는지 보는 숫자: 남은 손 확인 수, 최근 작업 기록 중 "끝낸 일을 다시 고친" 비율, 열린 버그 카드 수(docs/bugs.md).
#   Scripts/health.sh        최근 20개 기록 기준
#   Scripts/health.sh 50     최근 50개 기록 기준
# 다시 고친 기록 = 제목에 "고침"이 든 기록(작업 기록 규칙, /wrap-up 4번).
set -euo pipefail
source "$(dirname "$0")/lib.sh"
n="${1:-20}"
open=$(grep -cE '^(- \[ \]|[0-9]+\. )' "$ROOT/docs/checklist-manual.md" || true)
heads=$(ls "$ROOT"/docs/log/log*.md | sort | xargs grep -h '^## ' | tail -n "$n")
total=$(grep -c . <<<"$heads" || true)
fixes=$(grep -c '고침' <<<"$heads" || true)
pct=$(( total > 0 ? fixes * 100 / total : 0 ))
bugs=$(sed -n '/^## 열린 버그/,/^## /p' "$ROOT/docs/bugs.md" | grep -c '^### B-' || true)
flag=""
{ [ "$open" -gt 30 ] || [ "$pct" -gt 25 ]; } && flag=" → 새 기능보다 확인 자동화가 먼저(CLAUDE.md Workflow)"
echo "손 확인 ${open}개 · 다시 고친 비율 ${fixes}/${total} (${pct}%) · 열린 버그 ${bugs}개${flag}"
