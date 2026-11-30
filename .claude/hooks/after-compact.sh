#!/bin/bash
# SessionStart(compact): a context summary can drop what was in progress, so the
# "지금 하는 일" / "다음 할 일" sections of PROGRESS are put back in front of Claude.
# stdout of a SessionStart hook becomes context. Fails open: no file, no output.

progress="${CLAUDE_PROJECT_DIR:-$(pwd)}/docs/PROGRESS.md"
[ -f "$progress" ] || exit 0

echo "# 대화 압축 뒤 다시 읽기: docs/PROGRESS.md 지금 하는 일·다음 할 일"
echo "이어서 하기 전에 이 내용과 압축 요약이 다르면 PROGRESS를 기준으로 한다."
echo
awk '/^## /{on = ($0 == "## 지금 하는 일" || $0 == "## 다음 할 일")} on' "$progress"
exit 0
