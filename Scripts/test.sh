#!/bin/bash
# 테스트: NovelCore 단위 테스트, 앱 테스트를 돌리고, NovelCore가 iOS에서도 빌드되는지 확인한다.
#   Scripts/test.sh                     전체(주석 검사, NovelCore, 앱, iOS 빌드)
#   Scripts/test.sh ProjectModelTests   그 클래스·스위트만
#   Scripts/test.sh ProjectModelTests/testUndoAndRedoReorder   그 테스트 하나만
#   REPEAT=50 Scripts/test.sh <이름>  실패할 때까지 최대 50번(간헐 버그 잡기, /hunt-bug). 이름을 줄 때만
# 이름이 앱 테스트(Tests/AppTests)와 NovelCore 중 어디에 있는지는 스크립트가 찾는다(앱 테스트 대상 이름은 AppTests).
set -euo pipefail
source "$(dirname "$0")/lib.sh"
take_build_lock

core_test() {
  local log="$LOGS/core-test.log"
  if swift test --package-path "$ROOT/Packages/NovelCore" --scratch-path "$ROOT/build/spm" "$@" >"$log" 2>&1; then
    echo "✓ NovelCore 테스트 성공 · $(grep -hoE "Test run with [0-9]+ tests?( in [0-9]+ suites?)? passed" "$log" | sort -t' ' -k4 -n | tail -1)"
  else
    echo "✗ NovelCore 테스트 실패 · 전체 로그 build/logs/core-test.log"
    grep -E "error:|✘|recorded an issue" "$log" | head -30
    exit 1
  fi
}

app_test() {
  xb test "앱 테스트" -scheme NovelEditor -destination "platform=macOS" test "$@"
  grep -hoE "Executed [0-9]+ tests?, with [0-9]+ tests? skipped and [0-9]+ failures?|Executed [0-9]+ tests?, with [0-9]+ failures?" "$LOGS/test.log" | tail -1 | sed 's/^/  /'
}

if [ $# -gt 0 ]; then
  name="$1"
  type="(class|struct|extension) ${name%%/*}([^A-Za-z0-9_]|$)"
  rep="${REPEAT:-}"
  if grep -rqE "$type" "$ROOT/Tests/AppTests"; then
    app_test -only-testing:"AppTests/$name" ${rep:+-test-iterations "$rep" -run-tests-until-failure}
  elif grep -rqE "$type" "$ROOT/Packages/NovelCore/Tests"; then
    if [ -z "$rep" ]; then
      core_test --filter "$name"
    else
      # 한 번씩 따로 돌려 첫 실패에서 멈춘다. 그 실패의 로그가 build/logs/core-test.log에 남는다.
      for i in $(seq "$rep"); do
        (core_test --filter "$name") >/dev/null || { echo "✗ ${i}번째에 실패 · 전체 로그 build/logs/core-test.log"; exit 1; }
      done
      echo "✓ ${rep}번 모두 통과"
    fi
  else
    echo "✗ 테스트 \"${name%%/*}\"를 Tests/AppTests와 Packages/NovelCore/Tests에서 찾지 못했습니다"
    exit 1
  fi
  exit 0
fi

"$ROOT/Scripts/check-comments.sh"
core_test
app_test
xb ios-core "NovelCore iOS 빌드 확인" -scheme NovelCore -destination "generic/platform=iOS" build
