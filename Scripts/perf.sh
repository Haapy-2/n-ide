#!/bin/bash
# 성능 측정: 더미 작품(500회차 × 5,000자)을 만들고 릴리스 빌드로 재서 표로 보여준다. 결과는 build/logs/perf.log
#   Scripts/perf.sh                        전체 표
#   Scripts/perf.sh --compare HEAD~1 [10]  지금 코드와 그 커밋의 앱 실행 시간만 번갈아 잰다(기본 10번씩)
set -euo pipefail
source "$(dirname "$0")/lib.sh"
take_build_lock
DUMMY="$ROOT/build/perf/더미 500화.novel"
# 같은 500화에 1화만 그림 20장(PLAN 19장 6번): 그림 없는 더미와 메모리·CPU를 비교한다.
IMAGE_DUMMY="$ROOT/build/perf/더미 500화 그림.novel"
SPM=(--package-path "$ROOT/Packages/NovelCore" --scratch-path "$ROOT/build/spm")

if [ ! -d "$DUMMY" ]; then
  swift run -c release "${SPM[@]}" make-dummy-novel "$DUMMY" >"$LOGS/perf-dummy.log" 2>&1 \
    || { echo "✗ 더미 작품 생성 실패 · build/logs/perf-dummy.log"; exit 1; }
fi
if [ ! -d "$IMAGE_DUMMY" ]; then
  swift run -c release "${SPM[@]}" make-dummy-novel "$IMAGE_DUMMY" 500 10 300 --images 20 >"$LOGS/perf-dummy.log" 2>&1 \
    || { echo "✗ 그림 더미 작품 생성 실패 · build/logs/perf-dummy.log"; exit 1; }
fi

# launch_once <앱 실행 파일>: 한 번 띄워 "NOVEL_PERF launch_ms …" 한 줄을 낸다.
# 10초 안에 입력 가능 상태가 되지 않으면 멈춘 것으로 보고 끄고 "NOVEL_PERF launch_hung"을 낸다.
launch_once() {
  local run="$LOGS/perf-launch-run.log" pid
  NOVEL_PERF_OPEN="$DUMMY" NOVEL_PERF_LAUNCH=1 NOVEL_PERF_MEASURE=1 "$1" >"$run" 2>/dev/null &
  pid=$!
  for _ in $(seq 100); do kill -0 "$pid" 2>/dev/null || break; sleep 0.1; done
  if kill -0 "$pid" 2>/dev/null; then
    kill "$pid" 2>/dev/null || true
    echo "NOVEL_PERF launch_hung"
  fi
  wait "$pid" 2>/dev/null || true
  grep NOVEL_PERF "$run" || true
}

# 실행 시간은 기계 상태(부하·온도)에 따라 수십 ms 흔들려, 따로 잰 두 숫자로는 20ms 차이를 가릴 수 없다.
# 그래서 두 빌드를 번갈아 띄우고, 한 바퀴마다 먼저 띄우는 쪽을 바꿔 순서 효과도 지운다.
if [ "${1:-}" = "--compare" ]; then
  rev="${2:?비교할 커밋을 주세요 (예: Scripts/perf.sh --compare HEAD~1)}"
  rounds="${3:-10}"
  old=$(git -C "$ROOT" rev-parse --short --verify "$rev^{commit}" 2>/dev/null) || { echo "✗ 커밋 \"$rev\"를 찾지 못했습니다"; exit 1; }
  src="$ROOT/build/compare/src"
  rm -rf "$src" && mkdir -p "$src"
  git -C "$ROOT" archive "$old" | tar -x -C "$src"
  xb perf-compare-new "릴리스 빌드(지금 코드)" -scheme NovelEditor -configuration Release build
  XB_PROJECT="$src/NovelEditor.xcodeproj" XB_DERIVED="$ROOT/build/compare/DerivedData" \
    xb perf-compare-old "릴리스 빌드($old)" -scheme NovelEditor -configuration Release build
  rm -rf "$src"
  new_app="$DERIVED/Build/Products/Release/NovelEditor.app/Contents/MacOS/NovelEditor"
  old_app="$ROOT/build/compare/DerivedData/Build/Products/Release/NovelEditor.app/Contents/MacOS/NovelEditor"
  : >"$LOGS/perf-compare-new.txt"; : >"$LOGS/perf-compare-old.txt"
  launch_once "$new_app" >/dev/null; launch_once "$old_app" >/dev/null
  for i in $(seq "$rounds"); do
    if [ $((i % 2)) -eq 1 ]; then
      launch_once "$new_app" >>"$LOGS/perf-compare-new.txt"; launch_once "$old_app" >>"$LOGS/perf-compare-old.txt"
    else
      launch_once "$old_app" >>"$LOGS/perf-compare-old.txt"; launch_once "$new_app" >>"$LOGS/perf-compare-new.txt"
    fi
  done
  rm -f "$LOGS/perf-launch-run.log"
  python3 - "$LOGS/perf-compare-new.txt" "$LOGS/perf-compare-old.txt" "$old" <<'PY'
import re, statistics, sys
def read(path):
    text = open(path, encoding="utf-8").read()
    return [float(v) for v in re.findall(r"launch_ms ([0-9.]+)", text)], text.count("launch_hung")
new, new_hung = read(sys.argv[1]); old, old_hung = read(sys.argv[2]); name = sys.argv[3]
print("| 빌드 | 중앙값 | 최솟값 | 최댓값 | 멈춤 |")
print("|---|---|---|---|---|")
for label, v, hung in (("지금 코드(작업 폴더)", new, new_hung), (name, old, old_hung)):
    print(f"| {label} | {statistics.median(v):.1f}ms | {min(v):.1f}ms | {max(v):.1f}ms | {hung} |" if v else f"| {label} | 측정 실패 | | | {hung} |")
if new and old:
    d = statistics.median(new) - statistics.median(old)
    pairs = list(zip(new, old)); faster = sum(a < b for a, b in pairs)
    word = "느림" if d > 0 else "빠름"
    print(f"\n지금 코드가 {name}보다 중앙값 {abs(d):.1f}ms {word} · 짝지은 {len(pairs)}번 중 {faster}번 더 빨랐음 (첫 실행 한 번씩은 버림)")
PY
  exit 0
fi

log="$LOGS/perf.log"
if ! NOVEL_PERF_PROJECT="$DUMMY" swift test -c release "${SPM[@]}" --filter NovelCorePerformanceTests >"$log" 2>&1; then
  echo "✗ 성능 측정 실패 · 전체 로그 build/logs/perf.log"
  grep -E "error:|failed" "$log" | head -20
  exit 1
fi

# 앱 쪽: 편집기 키 입력·회차 전환·캔버스 (릴리스 빌드, 테스트에서 앱 내부를 쓰려고 testability만 켠다)
TEST_RUNNER_NOVEL_PERF_PROJECT="$DUMMY" xb perf-app "앱 성능 측정(릴리스)" -scheme NovelEditor -configuration Release \
  -destination "platform=macOS" ENABLE_TESTABILITY=YES test -only-testing:AppTests/EditorPerformanceTests -only-testing:AppTests/MemoryGrowthTests -only-testing:AppTests/CanvasPerformanceTests >/dev/null \
  || { echo "✗ 앱 성능 측정 실패 · build/logs/perf-app.log"; exit 1; }

# 앱 실행 시간: 6번 실행하고 첫 번째는 참고값으로만 쓴다(SPEC 8장: 한 번 실행한 적 있는 상태 기준).
xb perf-release-build "릴리스 빌드" -scheme NovelEditor -configuration Release build >/dev/null
APP="$DERIVED/Build/Products/Release/NovelEditor.app/Contents/MacOS/NovelEditor"
: >"$LOGS/perf-launch.log"
for _ in 1 2 3 4 5 6; do launch_once "$APP" >>"$LOGS/perf-launch.log"; done
rm -f "$LOGS/perf-launch-run.log"

# 대기 메모리: 5,000자 회차를 연 채로 30초 둔 뒤 실제 사용량(phys_footprint).
# 창 크기는 앱이 1100×760으로 고정한다(LaunchProbe.windowContentSize). 그래픽 버퍼가 창 넓이에 비례하기 때문.
# macOS 창 복원을 끈다: 지난번에 열려 있던 창이 함께 뜨면 값이 77 ↔ 89MB로 흔들렸다.
# 가만히 있을 때 CPU(PLAN 19장 6번 "열고 30초"): 30초와 70초에 누적 CPU 시간을 읽어 그 40초 동안의 사용률.
# ps의 CPU 시간은 10ms 눈금이라 40초면 한 눈금이 0.025%다(20초면 가끔 끼는 한 눈금만으로 0.05%가 된다).
# 10~30초 사이에는 macOS 창 복원이 창 그림을 한 번 압축해 저장한다(NSPersistentUI, 0.2초 안팎). 30초 뒤로는 0이다(sample로 확인).
# 같은 앱도 실행마다 80~104MB로 흔들려, 그림 회차가 늘린 몫은 두 작품을 번갈아 3바퀴 재고 바퀴별 차이의 중앙값으로 본다.
# CPU는 첫 바퀴에서만 잰다(바퀴마다 40초가 더 들어서).
idle_probe() {
  local project="$1" name="$2" with_cpu="$3"
  NOVEL_PERF_OPEN="$project" NOVEL_PERF_MEASURE=1 "$APP" -ApplePersistenceIgnoreState YES >/dev/null 2>&1 &
  local pid=$!
  sleep 30
  local before; before=$(ps -o time= -p "$pid" 2>/dev/null | tr -d " " || true)
  footprint -p "$pid" >"$LOGS/perf-$name.log" 2>&1 || true
  if [ -n "$with_cpu" ]; then
    sleep 40
    local after; after=$(ps -o time= -p "$pid" 2>/dev/null | tr -d " " || true)
    echo "NOVEL_PERF cpu_time ${before:-none} ${after:-none}" >>"$LOGS/perf-$name.log"
  fi
  kill "$pid" 2>/dev/null || true
  wait "$pid" 2>/dev/null || true
}
for round in 1 2 3; do
  cpu=""; [ "$round" = 1 ] && cpu=1
  idle_probe "$DUMMY" "memory-$round" "$cpu"
  idle_probe "$IMAGE_DUMMY" "memory-images-$round" "$cpu"
done

# 측정값에서 중앙값·최솟값·최댓값(키 입력은 p95)을 뽑아 표로 만든다.
python3 - "$log" "$LOGS/perf-app.log" "$LOGS/perf-launch.log" "$LOGS"/perf-memory-{1,2,3}.log "$LOGS"/perf-memory-images-{1,2,3}.log <<'PY'
import re, statistics, sys
core, app, launch = [open(p, encoding="utf-8", errors="replace").read() for p in sys.argv[1:4]]
plain_runs = [open(p, encoding="utf-8", errors="replace").read() for p in sys.argv[4:7]]
image_runs = [open(p, encoding="utf-8", errors="replace").read() for p in sys.argv[7:10]]
rows = []
def row(label, values, goal, unit="ms", stat="중앙값"):
    if not values:
        rows.append(f"| {label} | 측정 실패 | | | {goal}{unit} 이내 | 확인 필요 |"); return
    if stat == "p95":
        ordered = sorted(values); main = ordered[min(len(ordered) - 1, int(len(ordered) * 0.95))]
    else:
        main = statistics.median(values)
    ok = "통과" if main <= goal else "미달"
    rows.append(f"| {label} | {stat} {main:.1f}{unit} | {min(values):.1f}{unit} | {max(values):.1f}{unit} | {goal}{unit} 이내 | {ok} |")

m = re.search(r"testOpen500EpisodeProject\]' measured \[Clock Monotonic Time, s\].*?values: \[([^\]]+)\]", core)
row("500회차 작품 열기 (파일 읽기)", [float(v) * 1000 for v in m.group(1).split(",")] if m else [], 300)
def perf(name, text):
    m = re.search(rf"NOVEL_PERF {name} ([0-9.,]+)", text)
    return [float(v) for v in m.group(1).split(",")] if m else []
row("키 입력 1,000번 (5,000자 회차)", perf("keystroke_ms", app), 16, stat="p95")
row("키 입력 300번 (10만 자 회차, 글자 수 실시간)", perf("keystroke_realtime_100k_ms", app), 16, stat="p95")
row("키 입력 300번 (10만 자 회차 끝, 줄 번호 켬, 30번에 한 번 엔터)", perf("keystroke_line_numbers_100k_ms", app), 16, stat="p95")
row("키 입력 300번 (10만 자, 커서 100개, 화면 그리기까지)", perf("multi_cursor_100_keystroke_ms", app), 16, stat="p95")
row("회차 전환 (처음 여는 5,000자 회차)", perf("switch_ms", app), 50)
# 그림 회차(PLAN 19장 6번, 결정 41): 같은 측정에서 그림 없는 같은 본문과 비교한다.
row("그림 회차 키 입력 1,000번 (5,000자 + 그림 10장)", perf("image_keystroke_ms", app), 8, stat="p95")
def p95(values):
    ordered = sorted(values); return ordered[min(len(ordered) - 1, int(len(ordered) * 0.95))]
def extra(label, a, b, goal, use_p95):
    if not a or not b:
        rows.append(f"| {label} | 측정 실패 | | | {goal}ms 이내 | 확인 필요 |"); return
    stat = p95 if use_p95 else statistics.median
    d = stat(a) - stat(b)
    rows.append(f"| {label} | {'p95' if use_p95 else '중앙값'} +{d:.2f}ms | | | +{goal}ms 이내 | {'통과' if d <= goal else '미달'} |")
extra("　그림 없는 같은 본문보다 키 입력이 느려진 정도", perf("image_keystroke_ms", app), perf("image_keystroke_plain_ms", app), 1, True)
extra("그림 회차 전환 (그림 10장, 그림 없는 같은 본문 대비)", perf("image_switch_ms", app), perf("image_switch_plain_ms", app), 5, False)
# 타이핑 중 0.2초마다: 글자 수 하나가 바뀌어 작업 공간(사이드바 500회차 포함)이 다시 그려질 때까지. 한 프레임 기준.
row("글자 수 바뀜 → 화면 갱신 (사이드바 500회차)", perf("sidebar_count_ms", app), 16, stat="p95")
# 설정 창 슬라이더를 끌 때 본문에 새 모양 입히기. SPEC에 목표가 없어 한 프레임(16ms)을 기준으로 둔다.
row("설정 바꿔 모양 다시 입히기 (5,000자)", perf("style_5k_ms", app), 16)
row("설정 바꿔 모양 다시 입히기 (10만 자)", perf("style_100k_ms", app), 16)
# 글자 수 전체 계산(메인 스레드 밖). SPEC에 목표가 없어 입력 멈춤 뒤 한 프레임(16ms)을 기준으로 둔다.
row("글자 수 전체 계산 (5,000자)", perf("count_5k_ms", core), 16)
row("글자 수 전체 계산 (10만 자, 편집기 문자열)", perf("count_100k_bridged_ms", core), 16)
# 스냅샷 찍기(메인 스레드 밖): 50개 찬 회차에 비교 → 쓰기 → 정리. SPEC에 목표가 없어 회차 전환 목표(50ms)를 기준으로 둔다.
row("스냅샷 찍기 (5,000자, 50개 찬 회차)", perf("snapshot_5k_ms", core), 50)
row("스냅샷 찍기 (10만 자, 50개 찬 회차)", perf("snapshot_100k_ms", core), 50)
# 비교(메인 스레드 밖): 스냅샷을 누르면 바로 보여야 해서 100ms를 기준으로 둔다(SPEC에 목표 없음).
row("비교 (5,000자, 문단 30% 고침)", perf("diff_5k_ms", core), 100)
row("비교 (10만 자, 문단 30% 고침)", perf("diff_100k_ms", core), 100)
row("비교 (10만 자, 겹치는 문단 없음)", perf("diff_100k_unrelated_ms", core), 100)
# 작품 전체 검색(12단계, 메인 스레드 밖): 없는 문구로 500회차를 모두 읽고 찾기. SPEC 8장 목표 0.5초.
row("작품 전체 검색 500회차 (처음)", perf("search_500_first_ms", core), 500)
row("작품 전체 검색 500회차 (두 번째부터)", perf("search_500_ms", core), 500)
row("찾기만 500회차 × 5,000자 (파일 읽기 빼고)", perf("search_500x5k_ms", core), 500)
# 스냅샷 판 열기(11g): 목록·메모 50개 읽기 + 가장 최근 것과 비교까지. 비교와 같은 100ms 기준.
row("스냅샷 판 열기 → 비교 보임 (5,000자, 50개)", perf("panel_open_5k_ms", app), 100)
row("스냅샷 판 열기 → 비교 보임 (10만 자, 50개)", perf("panel_open_100k_ms", app), 100)
# 전체 바꾸기(13단계, 미결정 20): 더미 사본에서 "그는" 있는 회차 모두, 회차마다 스냅샷 두 개 + 본문 쓰기.
row("전체 바꾸기 500화 중 \"그는\" 있는 회차 모두", perf("replace_all_500_ms", app), 2000)
# 되돌리기(PLAN 14장 5번): 창을 열 때 회차마다 다시 감지(스냅샷·본문 읽기 + 비교), 모두 되돌리기(회차마다 되돌리기 전 스냅샷 + 본문 쓰기).
# 목표는 SPEC에 없어 검색(500ms)·바꾸기(2초)와 같게 잡았다(PLAN 미결정 26).
row("되돌리기 창 열기 500화 (다시 감지)", perf("revert_detect_500_ms", app), 500)
row("모두 되돌리기 500화", perf("revert_all_500_ms", app), 2000)
row("여러 회차 이름 변경 500화 (스냅샷까지)", perf("batch_rename_500_ms", app), 2000)
# 그동안 메인 스레드가 가장 오래 막힌 시간. 누른 뒤 화면이 멈추지 않는지 본다(판 열기와 같은 100ms).
row("여러 회차 이름 변경 500화 중 화면 멈춤", perf("batch_rename_500_main_gap_ms", app), 100)
# 스냅샷으로 되돌리기: 본문 통째 바꾸기(메인 스레드). 회차 전환과 같은 50ms 기준.
row("되돌리기 본문 바꾸기 (10만 자)", perf("restore_100k_ms", app), 50)
# 캔버스(PLAN 20장 7번): 물체 500(카드·글 상자)·선 600은 프레임 p95 8ms, 버티기 물체 5,000·선 6,000은 16ms.
# 도형·그림·손그림은 아직 없어 빠져 있다. 한 프레임은 바꾼 뒤 Core Animation에 넘길 때까지의 메인 스레드 시간.
row("캔버스 열기 (물체 500·선 600, 파일 해석부터)", perf("canvas_500_open_ms", app), 100)
row("캔버스 끌어 옮기기 (물체 500)", perf("canvas_500_pan_ms", app), 8, stat="p95")
row("캔버스 확대·축소 (물체 500)", perf("canvas_500_zoom_ms", app), 8, stat="p95")
row("캔버스 물체 끌기 (물체 500)", perf("canvas_500_drag_ms", app), 8, stat="p95")
row("캔버스 끌어 옮기기 (물체 5,000·선 6,000)", perf("canvas_5000_pan_ms", app), 16, stat="p95")
row("캔버스 확대·축소 (물체 5,000·선 6,000)", perf("canvas_5000_zoom_ms", app), 16, stat="p95")
row("캔버스 물체 끌기 (물체 5,000·선 6,000)", perf("canvas_5000_drag_ms", app), 16, stat="p95")
row("연재용 내보내기 10화 + 그림 30장 (zip)", perf("serial_export_zip_ms", app), 1000)
runs = [float(v) for v in re.findall(r"launch_ms ([0-9.]+)", launch)]
hung = launch.count("launch_hung")
row("앱 실행 → 입력 가능 (첫 실행 제외 5회)", runs[1:], 500)
def footprint_mb(text):
    m = re.search(r"phys_footprint:\s*([0-9.]+)\s*(KB|MB|GB)", text) or re.search(r"Footprint:\s*([0-9.]+)\s*(KB|MB|GB)", text)
    return float(m.group(1)) * {"KB": 1 / 1024, "MB": 1, "GB": 1024}[m.group(2)] if m else None

def cpu_percent(text):
    # ps time is [[dd-]hh:]mm:ss.cc; the probe reads it 40 seconds apart.
    m = re.search(r"NOVEL_PERF cpu_time (\S+) (\S+)", text)
    if not m or "none" in m.groups(): return None
    def seconds(value):
        total = 0.0
        for part in value.replace("-", ":").split(":"): total = total * 60 + float(part)
        return total
    return (seconds(m.group(2)) - seconds(m.group(1))) / 40 * 100

plain_mbs = [footprint_mb(text) for text in plain_runs]
pairs = [(p, i) for p, i in zip(plain_mbs, [footprint_mb(text) for text in image_runs]) if p is not None and i is not None]
measured = [mb for mb in plain_mbs if mb is not None]
if measured:
    plain_mb = statistics.median(measured)
    rows.append(f"| 대기 메모리 (5,000자 회차, 30초 뒤, 3번 중앙값) | {plain_mb:.1f}MB | {min(measured):.1f}MB | {max(measured):.1f}MB | 100MB 이내 | {'통과' if plain_mb <= 100 else '미달'} |")
else:
    rows.append("| 대기 메모리 | 측정 실패 | | | 100MB 이내 | 확인 필요 |")
if pairs:
    grew = [i - p for p, i in pairs]
    mid = statistics.median(grew)
    rows.append(f"| 그림 회차 메모리 (그림 20장, 30초 뒤, 그림 없는 같은 500화와 번갈아 {len(pairs)}바퀴, 차이 중앙값) | +{mid:.1f}MB | +{min(grew):.1f}MB | +{max(grew):.1f}MB | +20MB 이하 | {'통과' if mid <= 20 else '미달'} |")
else:
    rows.append("| 그림 회차 메모리 | 측정 실패 | | | +20MB 이하 | 확인 필요 |")
memory, memory_images = plain_runs[0], image_runs[0]
# 0%는 활동 상태 보기처럼 소수 첫째 자리로 0.0%, 곧 0.05% 미만이다.
for label, text in [("가만히 있을 때 CPU (5,000자 회차, 30~70초)", memory), ("가만히 있을 때 CPU (그림 회차, 30~70초)", memory_images)]:
    cpu = cpu_percent(text)
    if cpu is None:
        rows.append(f"| {label} | 측정 실패 | | | 0% | 확인 필요 |")
    else:
        rows.append(f"| {label} | {cpu:.2f}% | | | 0% | {'통과' if cpu < 0.05 else '미달'} |")

print("| 항목 | 기준값 | 최솟값 | 최댓값 | 목표 | 결과 |")
print("|---|---|---|---|---|---|")
print("\n".join(rows))
full = perf("multi_cursor_100_keystroke_full_layout_ms", app)
if full:
    ordered = sorted(full)
    print(f"\n참고: 커서 100개 키 입력을 본문 전체 레이아웃까지 재면 p95 {ordered[min(len(ordered) - 1, int(len(ordered) * 0.95))]:.1f}ms (앱은 이 몫을 뒤에서 나눠 한다)")
if runs: print(f"\n참고: 첫 실행 {runs[0]:.1f}ms")
if hung: print(f"주의: 실행 6번 중 {hung}번이 10초 안에 입력 가능 상태가 되지 않아 껐음")
# 회차 전환 메모리(MemoryGrowthTests): footprint/malloc 사용량(MB). 쌓이는지는 malloc 쪽으로 본다(목표 없음, 참고값).
m = re.search(r"NOVEL_PERF memory_switch (.+)", app)
if m: print(f"회차 전환 메모리 (footprint/malloc MB, 500회차 3바퀴 → 10만 자 회차 3번 열고 닫기): {m.group(1).strip()}")
PY
