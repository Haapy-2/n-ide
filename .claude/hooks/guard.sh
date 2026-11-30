#!/bin/bash
# PreToolUse guard for CLAUDE.md "Never" rules. Exit 2 blocks the tool call and sends stderr to Claude.
# Bypass-permissions mode still runs hooks, so this holds even when no prompt would appear.

input=$(cat)
tool=$(jq -r '.tool_name // empty' <<<"$input")
project="${CLAUDE_PROJECT_DIR:-$(pwd)}"
cwd=$(jq -r '.cwd // empty' <<<"$input")
[ -z "$cwd" ] && cwd=$(pwd)

block() {
  echo "막힘(CLAUDE.md Never): $1" >&2
  exit 2
}

inside() {
  case "$1" in
    "$project"|"$project"/*|"$HOME"/.claude/*|/private/tmp/claude-*|/tmp/claude-*|/dev/*) return 0 ;;
  esac
  return 1
}

# Write targets of a shell command: redirects, tee, mkdir/touch args, cp/mv/install/ln/rsync destination.
# Quoted text and heredoc bodies are dropped first so messages and file contents are not read as commands.
# Targets known only at run time ($VAR, `cmd`) are skipped; the hook only stops the plain spelling.
read -r -d '' WRITE_TARGETS <<'AWK'
{
  line = $0
  if (hd != "") { t = line; sub(/^[ \t]+/, "", t); if (t == hd) hd = ""; next }
  if (match(line, /<<-?[ \t]*['"]?[A-Za-z_][A-Za-z0-9_]*/)) {
    d = substr(line, RSTART, RLENGTH); sub(/^<<-?[ \t]*['"]?/, "", d); hd = d
  }
  gsub(/'[^']*'/, "", line); gsub(/"[^"]*"/, "", line)
  s = line
  while (match(s, /[0-9&]?>>?[|]?[ \t]*[^ \t&|;<>()]+/)) {
    tok = substr(s, RSTART, RLENGTH); s = substr(s, RSTART + RLENGTH)
    sub(/^[0-9&]?>>?[|]?[ \t]*/, "", tok); print tok
  }
  gsub(/[0-9&]?>>?[|]?[ \t]*[^ \t&|;<>()]*/, " ", line)
  n = split(line, segs, /&&|[|][|]|[;&|()]/)
  for (i = 1; i <= n; i++) {
    m = split(segs[i], w, /[ \t]+/); k = 1
    while (k <= m && (w[k] == "" || w[k] ~ /^[A-Za-z_][A-Za-z0-9_]*=/ || w[k] == "sudo" || w[k] == "command" || w[k] == "env")) k++
    if (k > m) continue
    c = w[k]; sub(/.*\//, "", c)
    if (c == "tee" || c == "mkdir" || c == "touch") {
      for (j = k + 1; j <= m; j++) if (w[j] != "" && w[j] !~ /^-/) print w[j]
    } else if (c == "cp" || c == "mv" || c == "install" || c == "ln" || c == "rsync") {
      last = ""; for (j = k + 1; j <= m; j++) if (w[j] != "" && w[j] !~ /^-/) last = w[j]
      if (last != "") print last
    }
  }
}
AWK

normalize() {
  awk -F/ '{ n = 0
    for (i = 1; i <= NF; i++) { if ($i == "" || $i == ".") continue; if ($i == "..") { if (n > 0) n--; continue }; p[++n] = $i }
    s = ""; for (i = 1; i <= n; i++) s = s "/" p[i]; print (s == "" ? "/" : s) }' <<<"$1"
}

check_shell_writes() {
  local t moves=""
  # After a cd the working folder is unknown here, so relative targets are not judged.
  grep -qE '(^|[;&|(][[:space:]]*)(cd|pushd)([[:space:]]|$)' <<<"$1" && moves=1
  while IFS= read -r t; do
    case "$t" in ""|*'$'*|*'`'*) continue ;; esac
    case "$t" in "~"|"~/"*) t="$HOME${t#\~}" ;; esac
    case "$t" in /*) ;; *) [ -n "$moves" ] && continue; t="$cwd/$t" ;; esac
    t=$(normalize "$t")
    inside "$t" || block "이 폴더 밖에 파일 만들기·고치기(셸): $t"
  done < <(awk "$WRITE_TARGETS" <<<"$1")
}

case "$tool" in
  Bash)
    cmd=$(jq -r '.tool_input.command // empty' <<<"$input")
    # Only look at git invocations; quoted commit messages may mention these words.
    git_parts=$(grep -oE '(^|[;&|(]|&&|\|\|)[[:space:]]*git([[:space:]]+-[cC][[:space:]]+[^[:space:]]+)*[[:space:]]+[a-z-]+[^;&|]*' <<<"$cmd" | sed -E 's/-m[[:space:]]+("[^"]*"|'"'"'[^'"'"']*'"'"')//g')
    check_shell_writes "$cmd"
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
    inside "$path" || block "이 폴더 밖에 파일 만들기·고치기: $path"
    ;;
esac
exit 0
