#!/bin/bash
# PreToolUse guard for CLAUDE.md "Never" rules. Exit 2 blocks the tool call and sends stderr to Claude.
# Bypass-permissions mode still runs hooks, so this holds even when no prompt would appear.

input=$(cat)
tool=$(jq -r '.tool_name // empty' <<<"$input")
project="${CLAUDE_PROJECT_DIR:-$(pwd)}"

block() {
  echo "막힘(CLAUDE.md Never): $1" >&2
  exit 2
}

case "$tool" in
  Bash)
    cmd=$(jq -r '.tool_input.command // empty' <<<"$input")
    # Only look at git invocations; quoted commit messages may mention these words.
    git_parts=$(grep -oE '(^|[;&|(]|&&|\|\|)[[:space:]]*git([[:space:]]+-[cC][[:space:]]+[^[:space:]]+)*[[:space:]]+[a-z-]+[^;&|]*' <<<"$cmd" | sed -E 's/-m[[:space:]]+("[^"]*"|'"'"'[^'"'"']*'"'"')//g')
    [ -z "$git_parts" ] && exit 0
    while IFS= read -r part; do
      sub=$(sed -E 's/^[^g]*git([[:space:]]+-[cC][[:space:]]+[^[:space:]]+)*[[:space:]]+([a-z-]+).*/\2/' <<<"$part")
      case "$sub" in
        push)
          grep -qE '(^|[[:space:]])(-f|--force|--force-with-lease|--force-if-includes|--mirror|--delete|-d)([[:space:]=]|$)|[[:space:]]\+[^[:space:]]' <<<"$part" \
            && block "force push·원격 브랜치 지우기"
          ;;
        rebase|filter-branch|filter-repo|replace) block "히스토리 다시 쓰기(git $sub)" ;;
        commit) grep -qE -- '--amend' <<<"$part" && block "히스토리 다시 쓰기(commit --amend)" ;;
        reset) grep -qE -- '--hard' <<<"$part" && block "git reset --hard(되돌릴 수 없음)" ;;
        checkout|switch)
          grep -qE '[[:space:]](-b|-B|-c|-C|--orphan)([[:space:]]|$)' <<<"$part" && block "main 말고 브랜치 만들기"
          ;;
        branch)
          grep -qE '[[:space:]](-m|-M|-c|-C|-d|-D)([[:space:]]|$)|git[^[:space:]]*[[:space:]]+branch[[:space:]]+[^-[:space:]]' <<<"$part" \
            && block "main 말고 브랜치 만들기·바꾸기"
          ;;
        remote)
          grep -qE '[[:space:]](add|set-url|rename|remove|rm)([[:space:]]|$)' <<<"$part" && block "원격 저장소 만들기·바꾸기(먼저 물어볼 것)"
          ;;
        add)
          grep -qE '\.novel([/[:space:]"'"'"']|$)' <<<"$part" && block "실제 원고(.novel) 커밋"
          ;;
      esac
    done <<<"$git_parts"
    ;;
  Write|Edit|NotebookEdit)
    path=$(jq -r '.tool_input.file_path // .tool_input.notebook_path // empty' <<<"$input")
    [ -z "$path" ] && exit 0
    case "$path" in
      "$project"/*|"$HOME"/.claude/*|/private/tmp/claude-*|/tmp/claude-*) ;;
      *) block "이 폴더 밖에 파일 만들기·고치기: $path" ;;
    esac
    ;;
esac
exit 0
