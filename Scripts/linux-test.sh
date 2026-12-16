#!/bin/bash
# 클라우드(리눅스) 세션용 NovelCore 단위 테스트. 맥에서는 Scripts/test.sh를 쓴다.
#   Scripts/linux-test.sh               NovelCore 단위 테스트 전체
#   Scripts/linux-test.sh SnapshotTests 그 스위트만
# Swift가 없으면 build/swift-linux에 받는다(약 1.1GB, download.swift.org 허용 필요).
# root로 돌면 권한 시험(읽기 금지 파일)이 늘 통과돼 버려서, 일반 사용자 novelci로 돌린다.
# 성능 테스트·더미 생성기는 맥 전용이라 리눅스에서는 빌드하지 않는다(Package.swift).
set -euo pipefail
source "$(dirname "$0")/lib.sh"
take_build_lock

VERSION=6.4.4
TOOL="$ROOT/build/swift-linux"
if [ ! -x "$TOOL/usr/bin/swift" ]; then
  mkdir -p "$TOOL"
  url="https://download.swift.org/swift-$VERSION-release/ubuntu2404/swift-$VERSION-RELEASE/swift-$VERSION-RELEASE-ubuntu24.04.tar.gz"
  curl -sSfL "$url" -o "$ROOT/build/swift-linux.tar.gz"
  tar -xzf "$ROOT/build/swift-linux.tar.gz" -C "$TOOL" --strip-components=1
  rm -f "$ROOT/build/swift-linux.tar.gz"
fi

log="$LOGS/linux-test.log"
args=(test --package-path "$ROOT/Packages/NovelCore" --scratch-path "$ROOT/build/spm-linux")
[ $# -gt 0 ] && args+=(--filter "$1")
run=("$TOOL/usr/bin/swift" "${args[@]}")
if [ "$(id -u)" = 0 ]; then
  id novelci >/dev/null 2>&1 || useradd -m novelci
  mkdir -p "$ROOT/build/spm-linux" "$ROOT/build/tmp"
  # 테스트가 build/ 안(tmp, samples)에 쓰므로 넘겨준다. 툴체인·잠금·로그는 root 것으로 둔다.
  find "$ROOT/build" -mindepth 1 -maxdepth 1 ! -name swift-linux ! -name .lock ! -name logs -exec chown -R novelci {} +
  chown -R novelci "$ROOT/Packages/NovelCore"
  run=(runuser -u novelci -- env HOME=/home/novelci "${run[@]}")
fi
if "${run[@]}" >"$log" 2>&1; then
  echo "✓ NovelCore 리눅스 테스트 성공 · $(grep -hoE "Test run with [0-9]+ tests?( in [0-9]+ suites?)? passed" "$log" | tail -1)"
else
  echo "✗ NovelCore 리눅스 테스트 실패 · 전체 로그 build/logs/linux-test.log"
  sed 's/\x1b\[[0-9;]*m//g' "$log" | grep -E "error:|recorded an issue" | sort -u | head -30
  exit 1
fi
