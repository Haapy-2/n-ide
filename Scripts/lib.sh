# 스크립트 공통 부분: 경로와 xcodebuild 실행 방식. 직접 실행하지 않고 다른 스크립트가 불러 쓴다.
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DERIVED="$ROOT/build/DerivedData"
LOGS="$ROOT/build/logs"
mkdir -p "$LOGS"

# xb <로그 이름> <설명> <xcodebuild 인자...>  (다른 프로젝트·DerivedData는 XB_PROJECT·XB_DERIVED로)
# 성공하면 한 줄 요약, 실패하면 오류 부분만 보여준다. 전체 로그는 build/logs/<로그 이름>.log
xb() {
  local name="$1" label="$2"; shift 2
  local log="$LOGS/$name.log" result="$LOGS/$name.xcresult" start=$SECONDS
  rm -rf "$result"  # 결과 묶음도 홈 폴더 임시 위치가 아니라 build/ 안에 남긴다
  if xcodebuild -project "${XB_PROJECT:-$ROOT/NovelEditor.xcodeproj}" -derivedDataPath "${XB_DERIVED:-$DERIVED}" -resultBundlePath "$result" "$@" >"$log" 2>&1; then
    echo "✓ $label 성공 ($((SECONDS - start))초) · 로그 build/logs/$name.log"
  else
    echo "✗ $label 실패 · 전체 로그 build/logs/$name.log"
    grep -E "error:|: failed|FAILED|✘|recorded an issue|Fatal error" "$log" | sort -u | head -30
    return 1
  fi
}

# take_build_lock: 빌드·테스트는 한 번에 하나만 돌린다(8GB 기계, 둘이 build/DerivedData를 같이 쓰면 깨진다).
# 빌드·테스트 스크립트가 맨 앞에서 부른다. 안에서 부른 스크립트(run.sh → build.sh)는 환경 변수로 잠금을 물려받는다.
# 잠근 프로세스가 죽어 남은 잠금은 넘겨받는다. 잠그면서 이틀 넘은 결과 묶음(.xcresult)도 지운다(실험 때 쌓여 수 GB가 된다).
take_build_lock() {
  [ "${NOVEL_BUILD_LOCK:-}" = "$ROOT" ] && return 0
  local lock="$ROOT/build/.lock" pid
  if ! mkdir "$lock" 2>/dev/null; then
    pid=$(cat "$lock/pid" 2>/dev/null || true)
    if [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null; then
      echo "✗ 다른 빌드·테스트가 돌고 있습니다($(cat "$lock/what" 2>/dev/null), pid $pid). 끝난 뒤 다시 돌리세요"
      exit 1
    fi
    rm -rf "$lock"
    mkdir "$lock"
  fi
  echo $$ >"$lock/pid"
  basename "$0" >"$lock/what"
  export NOVEL_BUILD_LOCK="$ROOT"
  trap "rm -rf '$lock'" EXIT
  find "$LOGS" -maxdepth 1 -name '*.xcresult' -mtime +1 -exec rm -rf {} +
}
