# 진행 상황

마지막 갱신: 2026-12-18 · 세션마다 읽는 문서라 "지금"만 둔다. 지난 일 [HISTORY.md](HISTORY.md), 이유·근거·에러 [log/](log/), 성능 기록 [perf-history.md](perf-history.md), 사용자 손 확인 [checklist-manual.md](checklist-manual.md), 단계 계획 [PLAN.md](PLAN.md).

## 지금 상태

- **만든 것**: 1~13단계, 회차 묶음, 안전 단계 1~5, 13-1(여러 회차 이름 바꾸기), 13-2(⌘D 여러 커서), 14-1 ②(NovelCore 그림 줄 `ImageLine`), 14-1 ③a(그림 표시·한 덩어리 규칙·깨진 링크 상자), 14-1 ③b(그림 넣기: 메뉴·붙여 넣기·끌어 놓기, 깨진 상자 메뉴), 14-1 ③-1a(사이드바 그림 칸 뼈대), 14-1 ③-1b(그림 칸 끌어 놓기·미리 보기), 14-1 ③-1c(그림 칸 오른쪽 클릭 메뉴). 사이드바 그림 칸(③-1) 끝. 14-1 ④(자르기·돌리기), 14-1 ⑤(안 쓰는 그림 정리·연재용 내보내기). 단계별 내용은 [HISTORY.md](HISTORY.md).
- **마지막 확인**(2026-11-29): 빌드 성공, 테스트 통과(NovelCore 342개·앱 398개, 건너뜀 18, 2026-11-30), NovelCore iOS 빌드 성공. 실제 앱 확인 목록(`docs/checklist-real-app.md`) 14항목 모두 통과. 흐름 끊김 8가지는 실제 앱에서 확인.
- **설계만 끝, 코드 없음**: 삽화 앱 쪽 남은 것(PLAN 19장, 14-1 ⑥), 자료·플롯(PLAN 20장, 15단계). 결정 30~41·52·53·55·56, 그 단계에서 물을 것은 미결정 42~47.
- **성능**: 마지막 `Scripts/perf.sh` 전체는 2026-12-17(24장 0단계 끝): 앱 실행 502.8ms 미달 말고 모두 통과(`--compare HEAD`로 HEAD와 차이 없음, 17단계). 키 입력 p95 3.9ms, 회차 전환 2.7ms, 대기 메모리 95MB, 캔버스 물체 5,000·선 6,000 확대 p95 7.7ms. [perf-history.md](perf-history.md).
- **사이드바 버그 셋 고침**(2026-12-05): 폭 제한 200~340 무시, 폭 조절 커서 없음, 끄는 동안 초록 신호등 튐(신호등 7pt 내리기 없앰). 사용자 확인 "둘 다 고쳐짐". [log26-12-05](log/log26-12-05.md)
- **성능 측정 정책**(2026-12-08 바꿈): `Scripts/perf.sh`는 큰 단계(예: 15-2) 끝이나 사용자가 말할 때만. 미달이어도 멈추지 않고 기록하고 계속(앱 실행 미달은 `--compare HEAD`로 먼저 다시 잼).
- **검증 도구 함정**: 실제 앱 실행과 `keys`는 샌드박스 밖에서. 한글 자판에서 컴퓨터 유스 `cmd+글자`는 키 코드 0. 사이드바 회차 줄 `app_click`은 회차를 바꾸지 않으니 회차 메뉴를 쓴다(클릭 자체를 확인하려면 전체 화면 제어). 백그라운드 `app_menu`는 붙여넣기를 거절해 전체 화면 제어로 편집 메뉴를 클릭한다. 클립보드는 AppKit(`swift -e`)으로 올린다(osascript는 비었음). 열기 창은 다른 프로세스라 글자를 못 친다. 백그라운드 `app_drag`로는 목록 끌기가 시작되지 않는다(전체 화면 제어로 천천히).
- **일하는 방식**(2026-12-14 바꿈, PLAN 22장): 목표를 통째로 맡기고 조각마다 가벼운 마무리, 전체 마무리는 목표 끝에. 전체 마무리 때 `Scripts/health.sh`(손 확인 162개·다시 고친 비율 14%, 손 확인 30개 넘으면 확인 자동화가 먼저). AI가 못 해낸 일은 [impossible.md](impossible.md).
- **화면 스크린샷**: 실제 앱 화면 86장이 `docs/ui/` 영역별 폴더, 목록은 `docs/ui/README.md`. `docs/design-snapshots/`는 화면 밖에서 그린 그림이라 사이드바가 하얗다.

## 지금 하는 일

**PLAN 24장 1단계 회차 연결 진행 중(2026-12-18)**: 미결정 여덟 가지 "추천대로"(결정 91, 24장 5번 세부). **1a 끝**: 카드 `회차 잇기` 메뉴, 링크 줄 "↗ 22화 제목"/"↗ 1화 · 3화"/"외 n", 링크 클릭 → 집필 창을 앞으로 그 회차(`ProjectModel.manuscriptRequest`). 보관했던 stash는 꺼내 씀(이제 없음). **1b 끝**: 링크로 연 원고는 마지막 쓰던 문단 1초 강조(`TextReveal.lastPlace`). 지금은 클릭·⌘클릭 모두 원고로 감, 1d가 생기면 클릭 = 엿보기. 엿보기 판 시안은 `jieum-complete.html`에 그려 사용자 확인 기다림. **1c 끝**: 설계 창 툴바 `따라가기` 스위치(이 Mac에 기억), 집필 창 회차를 바꾸면 지금 플롯에서 이어진 카드(맨 위 왼쪽)를 고르고 화면 밖이면 가운데로(`ProjectModel.writingEpisode`, `App/Workspace/DesignWindowLink.swift`). 다음은 1d(시안 확인 받은 뒤, 결정 68 한 벌 구조, 자동 시험·perf.sh), 그다음 1단계 끝 `/wrap-up`. [log26-12-18](log/log26-12-18.md)

**설정 창 칸 더함(2026-12-17)**: 일반 › 사이드바 `가장자리에 올리면 잠깐 보이기`, 새 탭 `캔버스`의 `카드 잇기`(둘 다 PLAN 21장 8번대로 칸만, 흐림 + "준비 중이에요"). 연재 상태 색·등록한 이름 밑줄은 24장 3·2단계에서.

**PLAN 24장 0단계 끝(2026-12-17)**: 손 확인 74 → 30(목표 30 이하). 실제 앱 시나리오 `verify-noveleditor/features/`의 `캔버스.md`·`그림-칸-넣기-자르기.md`와 `설계-창.md`·`토스트.md`·`회차-만들기-전환.md` 추가 절, 접근성 이름 읽는 `ax.swift`. B-005(⌘Z 확인 창 문구가 늘 "본문은 바뀌지 않아요") 고침. B-003(작품 전환 창이 키 창이 안 돼 ↩가 원고에 줄바꿈) 고침(결정 90, `App/Picker/PickerWindowFocus.swift`). B-004(한 카드만 면 점 안 뜸) 재현 안 됨. 보관한 ⑥의 `linkFont` 오류는 고침(12-18 1a로 꺼내 씀). 검증 함정: 열린 회차는 자동 저장이 늦어 파일을 읽기 전 ⌘S(`keys c1`).

**버그 찾기 과정 개선(2026-12-16)**: 버그 장부 `docs/bugs.md`(카드 양식), `/hunt-bug` 스킬(카드 → 실패하는 테스트 → 재현 안 되면 증거: `REPEAT=50 Scripts/test.sh <이름>`, `Scripts/crash-reports.sh`, 임시 `Logger`, 가설표), 큰 단계 끝 `/wrap-up`에 충돌 보고서·Thread Sanitizer·`reviewer` 검토 에이전트, `health.sh`에 열린 버그 수. 앱 코드는 안 바꿈. 맥에서 처음 쓸 때 `REPEAT`(앱 테스트)·TSan 명령이 실제로 도는지 한 번 확인할 것.

**클라우드 NovelCore 테스트(2026-12-16)**: 리눅스에서 `Scripts/linux-test.sh`로 NovelCore 단위 테스트(393개)가 돈다. 앱 빌드·테스트는 여전히 맥.

**완성 시안을 명세로(2026-12-16)**: 23장 방향이 다 만들어진 모습을 시안 `docs/mockups/jieum-complete.html`로 만들고(사용자 "아주 마음에 들어"), 차이 목록 `jieum-complete-gaps.md`, 구현 순서 PLAN 24장(0 확인 자동화 → 1 회차 연결 → 2 설정집 → 3 연재 → 4 떡밥 → 5 돌아보기 → 관문 30일 → 6~8), 미결정 86~89, 일하는 방식 규칙 셋(시안 대조·새 파일 세 경우 테스트·단계 첫머리 미결정 묶음)과 편집기 조각 perf.sh를 CLAUDE.md·`/wrap-up`·PERFORMANCE에 더함. 순서는 결정 83 그대로라 다음 일은 바뀌지 않음.

**개선 방향 심층 리서치(2026-12-16)**: 사용자 요청으로 세계 최고 글쓰기 도구·웹소설 작법·글쓰기 심리학·텍스트 분석 알고리즘·HCI를 6갈래로 조사 중. 노트 `docs/research/research_notes/`, 보고서 `docs/research/reports/세계 최고 웹소설 도구 개선 방향.md`. 코드는 안 바꿈.

**확인 자동화(2026-12-14~)**: (가) 테스트 묶음 끝, (나) '줄 안 이름 칸'·회차 옮기기·11e 스냅샷 되돌리기·앱 밖 변경·글자 수·작품 검색·토스트·11단계 스냅샷·단축키·상태 줄·편집기 설정·목표 글자 수 끝, 2026-12-16 11f 줄 번호·11d 비교 판·오른쪽 여백·⌥클릭·회차 묶음·조합 중 회차 전환·흐름 끊김·설계 창 끝, 손 확인 162 → 76. 남은 (나) 후보: 15-2d 캔버스 칸, 70b·70c·15-4 캔버스, 그림 칸(③-1a·③b·④), 15-1d 위치 기억·자료 끌기, 커서 설정, 회차 줄 28pt. 찾은 버그·물을 것 셋은 [log26-12-16](log/log26-12-16.md) 에러 (1)~(3). 마우스 hover처럼 도구로 안 되는 것은 손 확인에 남김. 다음은 남은 (나) 시나리오(`verify-noveleditor/features/`, 실제 앱·전체 화면 제어). esc는 `keys`로 보내지 말 것(세션이 멈춤).

**버그 셋 고침(2026-12-14)**: 형식 틀린 캔버스 파일에서 저장 멈춤(`writeCanvas`가 처음 보는 바이트는 전체를 읽어 못 읽으면 `.broken-…`로 옆에 둠), 검증 도구에서 설계 창 1100×760(`NOVEL_PERF_MEASURE`일 때만), 위아래로 나란한 두 카드의 꺾은선 조절점이 안 움직임. [log26-12-14](log/log26-12-14.md)

**확인 자동화 준비(2026-12-14)**: 결정 82·83(사용자 "추천대로"), 손 확인 162개를 (가) 테스트 12 · (나) 시나리오 120 · (다) 사람 30으로 나눈 표를 PLAN 22장 2번에. 이 클라우드 세션은 리눅스라 만들기는 맥 세션에서.

**일하는 방식 바꾸기 끝(2026-12-14)**: 오스마니 글("야망이 에이전트의 병목")을 프로젝트에 맞춰 CLAUDE.md "Workflow"·`/wrap-up`·PLAN 22장·`docs/impossible.md`·`Scripts/health.sh`를 고침. 코드는 안 바꿈.

**결정 70 연결선 끝(2026-12-11)**: 결정 81로 15-4는 a 색·b 선 모양까지로 끝내고 도형·그림은 미뤘다. **70a·70b**: NovelCore `CanvasSides.swift`(면, 붙을 곳 `attachTarget` 24pt(미결정 75), 같은 두 카드는 면만 바꿈), 파일 `startSide`·`endSide`, 앱 면 점·따라오는 선 `CanvasConnectLayer`, 점 클릭 → 이동 → 클릭(끌기도), esc 취소, 누른 자리로 붙을 곳을 정함. **70c**: NovelCore `CanvasRoute.swift`(직선·꺾은선·곡선 `CanvasLineRoute`, 그릴 길 `CanvasLinePath`, 조절 `bend`(끝점 사이 기본 자리에서 얼마나 옮겼나, 카드를 옮겨도 유지), `bend(_:through:)`·`resetShape`), 파일 `route`·`bend`(모르는 route는 직선으로 그리되 그대로 남김). 앱: `CanvasLineLayer.shape(path, style)`, 고른 선 하나의 네모 조절점(곡선 1개, 두 번 꺾인 선 3개, 한 번 꺾인 선은 없음)을 끌면 ⌘Z 한 번, 메뉴 `캔버스 > 선 > 직선/꺾은선/곡선`·`모양 되돌리기`와 선 오른쪽 클릭, 새 선은 마지막 종류(`canvasLineRoute`). 손 확인 [checklist-manual.md](checklist-manual.md) "70c"·"70b"·"15-4a"·"15-4b".

**줄 안 이름 칸 끝(2026-12-08)**: 이름 바꾸기·새 이름은 확인 창 대신 그 줄의 `InlineNameField`(`App/Workspace/InlineNameField.swift`), 자료·플롯 `DocumentNaming`, 회차·묶음 `EpisodeNaming`. 목록 키 처리기는 이름 칸이 열려 있으면 비켜남(안 그러면 ↩를 가로챔). 여러 회차 묶기만 확인 창. 손 확인 [checklist-manual.md](checklist-manual.md) "줄 안 이름 칸".

**14-3 접근성 보강 마무리 끝(2026-12-08)**: PR #5가 맥에서 빌드·테스트 통과(앱 431개·NovelCore 371개). 결정 61 실패 토스트(`Toast.failureImage`)는 누르거나 다음 토스트가 올 때까지 남음, 결정 62 `모두 바꾸기` 확인 창 기본 버튼 `취소`(실제 앱에서 ↩ 두 번 → 안 바뀜 확인). 남은 것은 사용자 손 확인 [checklist-manual.md](checklist-manual.md) "접근성 보강". 결정 63(빠른 이동 창)은 14단계 뒤, 64(키보드 길)는 15-2d에.

**15-3 무한 캔버스·확대·성능 끝(2026-12-08, 실제 앱 확인)**: 그리기는 물체마다 Core Animation 층(결정 42), 화면 근처만 층을 둔다. 자리: `App/Design/CanvasBoardView.swift`(그리기·마우스·키보드·확대, AppKit 예외), `CanvasObjectLayer.swift`(카드·글 상자 층), `CanvasBoard.swift`(SwiftUI 감싸개, 사라질 때 쓰던 글 확정), `CanvasPane.swift`(열린 상태·메뉴 명령·비율 표시), `CanvasEditSession.swift`(⌘Z), 카드 글 칸 `App/Editor/CardTextView.swift`, NovelCore `CanvasViewport.swift`(보이는 영역·확대 10~400%). 캔버스 메뉴 `확대 ⌘=`·`축소 ⌘-`·`실제 크기 ⌘0`·`모두 보기`, ⌫ 지우기 됨. 저장기가 캔버스를 떠나기 전 `CanvasAutosaver.willLeave`를 알려 쓰던 카드 글을 먼저 넣는다. 글 쓰는 중에는 확대 안 함. 성능 측정 `Tests/AppTests/CanvasPerformanceTests.swift`. 남은 측정: 100% 넘는 확대, 멈춘 뒤 선명하게 다시 그리기.

14-1 ⑥ 끝(2026-11-30): 삽화(14-1)는 ① ~ ⑥ 모두 끝. 지금은 **버그 가능성 더 찾아 고치기**(사용자 "알아서 버그 가능성 찾아서 고쳐"): 그림 바꾸기 대소문자, 읽을 수 없는 `project.json`, 휴지통으로 옮기는 사이 자동 저장이 파일을 다시 만들던 것(`EpisodeAutosaver.seal`), 열린 작품 폴더 이름을 바꾸면 옛 경로에 빈 작품 폴더가 다시 생기던 것은 고침. 저장·검색·외부 변경·그림 색인·스냅샷 정리는 읽었고 새로 찾은 것 없음. 남은 추정은 PLAN 18장 1번. 버그 찾기는 여기서 멈추고 **15-1 진행 중**(사용자 "플롯 만드는 작업도 해", 결정 58). 15-1a(형식 3)·15-1b(사이드바 자료·플롯 칸)·15-1c(자료 문서·플롯 메모를 회차와 같은 편집기·자동 저장기로 열어 쓰기, 파일 자리는 NovelCore `BodyLocations.swift`의 `ProjectStore.bodies`, 화면은 `WorkspaceView.openDocument`/`openBody`) 끝. **결정 59(2026-12-05): 자료·플롯은 집필 창과 따로 뜨는 "설계 창"으로**(PLAN 20장 0번, 시안 `docs/mockups/jieum.html` "나란히 보기"·"설계 창 · 자료 문서"). 그래서 칸 순서 설정(결정 31)은 필요 없어졌다. **14-2 지음 디자인 맞추기 끝**(2026-12-05, [mockups/jieum-gaps.md](mockups/jieum-gaps.md) A·B 모두 지움, 남은 C는 설계 창·집중 모드 단계 몫). **15-1d d1 끝**(2026-12-05: 빈 설계 창 `App/Design/DesignWindow.swift`, 윈도우 메뉴 ⌘1/⌘2 `App/WindowCommands.swift`, 집필 창이 닫히면 설계 창도 닫힘 `App/Workspace/OpenProjects.swift`). **d2 끝**(2026-12-05: 자료·플롯은 설계 창에서만, `WorkspaceView` 역할 `.design`, 자료 저장기 `ProjectModel.documentAutosaver`). **d3 끝**(2026-12-05: 창 위치·크기·사이드바 닫힘을 작품 폴더별로 기억 `App/Workspace/ProjectWindowMemory.swift`, `설계 창을 옆에 놓기` ⌥⌘2와 되돌리기 `ProjectWindowPlacement.swift`). **d4 끝**(2026-12-05: 설계 창 자료·플롯 트리를 끌어 순서 바꾸기·폴더 안팎으로, `DocumentTreeList.dropPlace`, NovelCore `DocumentTree.moving(_:to:in:)`). **15-1 끝.** **15-2a 끝**(2026-12-05: 캔버스 형식 NovelCore `CanvasFile.swift`·`CanvasObject.swift`, 읽기·쓰기·깨짐 처리 `CanvasStore.swift`, 기록은 결정 60 ⌘Z + 떠날 때 스냅샷). **15-2b 끝**(편집 연산 `CanvasEditing.swift`, 연결선 끝점 `CanvasGeometry.swift`). **15-2c 끝**(저장기 `App/Design/CanvasAutosaver.swift`: `open`·`edit`·`beginDrag/endDrag`·`leave`·`close`·`checkDisk`·충돌 고르기, `ProjectModel.canvasSaver`, 설계 창 닫힘·종료 때 저장과 떠날 때 스냅샷, NovelCore 조건부 쓰기 `writeCanvas(_:id:ifDiskIs:)`·`canvasOnDisk`·`CanvasSnapshots.swift`). 다음은 15-2d(PLAN 20장 8번 ② 나눔). (지난 순서: d1 빈 창·⌘1/⌘2·창 생애 → d2 자료·플롯 옮기기 → d3 위치 기억·옆에 놓기·사이드바 여닫기 → d4 끌어 옮기기, PLAN 20장 8번)(자료·플롯 칸과 자료 문서 편집을 설계 창으로 옮기기, ⌘1/⌘2, 창 생애·저장 대기·위치 기억, `설계 창을 옆에 놓기`). 자료 끌어 옮기기는 15-1d에서 함께. 그다음 큰 단계 **15-2**: 캔버스 데이터·카드·글 상자·연결선(PLAN 20장 8번 ②, `plot/<ID>.canvas.json`), 그 전에 캔버스 기록 방식(⌘Z+떠날 때 스냅샷, 결정 58에서 미룸)을 묻는다.

그림 코드 자리: 칸 `App/Images/ImagePanel.swift`, 메뉴·확인 창·칸에서 자르기 `ImagePanelHost.swift`, 모든 회차 바꾸기 `ImageSwap.swift`, 자르기·돌리기 창 `ImageEditSheet.swift`, 그리기·저장 `ImageEditRendering.swift`(메인 밖), 새 사본·이름 `ImageEditing.swift`, 색인 `ImageUsageIndex.swift`, 구역 틀 `App/Workspace/SidebarSections.swift`(`GeometryReader` 쓰지 말 것, `.layoutPriority`는 맨 바깥), 본문 메뉴 `App/Editor/ImageInsertion.swift`(`editImageMenuItems`), NovelCore `ImageUsage.swift`·`ImageEdit.swift`. 실제 앱 시험: 검증 작품 `images/`에 그림·회차에 그림 줄을 넣고 그 회차를 연다(앱이 먼저 연 회차는 파일을 나중에 넣으면 회색 상자). 칸 키보드·끌기·오른쪽 클릭·창 모서리 끌기는 전체 화면 제어로. 열기 창은 사이드바 n-ide → build → verify → run.

손 확인 거리: [checklist-manual.md](checklist-manual.md) "흐름 끊김 8가지"·"④ 자르기·돌리기"·"③-1a 그림 칸"·"⌥클릭 커서"·"미끄러지는 커서"·"③b".

## 다음 할 일

1. **PLAN 24장 1단계 1d 엿보기**: 사용자가 시안(`jieum-complete.html` 플롯 캔버스 링크 클릭)을 확인하면 만든다. 엿보기 판 클릭 = 엿보기, ⌘클릭 = 원고로 나눔. 남길 기준 2027-01-18.
2. 2027-01-13: 캔버스 꾸미기(15-4 색·선 모양, 70c)를 매주 쓰는지 사용자에게 묻고, 안 쓰면 빼자고 제안(결정 82).

아래 남은 일은 위 순서 어디에 넣을지 사용자가 정한다(정하기 전에 알아서 진행할 때는 위 1번부터):

- PLAN 18장 2번 흐름 끊김 중 남은 #4(돌아가기)·#8(문단 되살리기)·#10(글자 크기)·#11(갑자기 죽을 때 백업)·#12, 그리고 `바꿀 말` ↩ 두 번이면 확인 창 기본 버튼(`모두 바꾸기`)으로 바로 바뀌는 것(스냅샷·되돌리기는 있음). 미결정 29.
- 17장 중간 항목(6~10, 12)은 17단계 전에 한 단계로.
- 17단계: 앱 실행 시간(500ms 경계)을 구간별로 재고, 전체 바꾸기·모두 되돌리기가 perf.sh 안에서만 느린 까닭(PLAN 6장 20번 ⓓ)도 찾는다.
- [checklist-manual.md](checklist-manual.md)의 손 확인은 사용자가 한다.

## 알려진 문제

- perf.sh 안에서만 전체 바꾸기·모두 되돌리기가 2초, 앱 실행이 500ms 경계를 넘을 때가 있다(11-24 미달, 11-28 통과). 17단계.
- 열린 버그는 [bugs.md](bugs.md) 카드로 관리(B-001 설계 창 자료 ⌘Z, B-002 캔버스 뒤 설계 창 이동, B-004 캔버스 한 카드 면 점).
- 찾았지만 드물거나 확인이 필요해 남긴 버그는 PLAN 18장 1번.
- 창 실행 취소의 "전체 바꾸기"는 자기 바꾸기가 아니라 "가장 최근에 되돌릴 것이 남은 바꾸기"의 창을 연다(최근 것부터 규칙과 같아 그대로 둠).
- 디자인 스냅샷 `11-snapshot-panel`은 "지금" 시각으로 그려져 실행할 때마다 시각 글자만 바뀐다.
- 디자인 스냅샷은 창을 화면 밖에서 그려 **사이드바가 통째로 하얗게 찍힌다**. 사이드바는 실제 앱으로 확인한다(자동으로 찍으려면 화면 기록 권한이 필요해 보류).
- 작품 폴더를 옮기거나 이름을 바꾸면 옛 경로의 창 기억(`projectWindows.<경로>`)이 설정에 남는다(동작 문제는 없음, 코드 검토 2026-12-05).
- 글자 수가 없는 옛 작품의 회차는 열기 전까지 사이드바 숫자가 비어 있다.

## 최근 끝낸 일

최근 다섯 줄만. 전체는 [HISTORY.md](HISTORY.md).

| 날짜 | 한 일 |
|---|---|
| 2026-12-17 | PLAN 24장 0단계 확인 자동화 끝: 손 확인 74 → 30, 캔버스·그림 칸·설계 창·사이드바·토스트 실제 앱 시나리오, B-005 확인 창 문구 고침, B-003 실제 버그로 확정(미결정 90). [log26-12-17](log/log26-12-17.md) |
| 2026-12-14 | 일하는 방식 바꿈(PLAN 22장): 목표를 통째로 맡기기·조각은 가벼운 마무리, 손 확인 30개·다시 고친 비율 25% 넘으면 확인 자동화 먼저(`Scripts/health.sh`), 기능마다 남길 기준(미결정 82), AI가 못 한 일 목록 `docs/impossible.md`. [log26-12-14](log/log26-12-14.md) |
| 2026-12-11 | 15-4b 캔버스 선 모양: 점선·화살표·굵기 1~2.5pt(`캔버스 > 선`, 선 오른쪽 클릭), 새 선은 마지막 모양, 기본 1.5pt(결정 79)·선 색 없음(결정 80). [log26-12-11](log/log26-12-11.md) |
| 2026-12-11 | 15-4a 캔버스 카드 색 8가지(`캔버스 > 색`, 카드 오른쪽 클릭), ⌘Z 한 번, 모르는 색은 회색으로 보이되 파일 값 그대로. D3 카드 높이 실제 앱 확인 끝. [log26-12-11](log/log26-12-11.md) |
| 2026-12-08 | 이름 바꾸기·새 이름을 코드 편집기 파일 트리처럼 줄 안 이름 칸으로(회차·묶음·자료·플롯), ⌘N 뒤 바로 이름 칸(18장 #13). 칸은 종이 쪽지 모양(paper·rule 1pt·6pt). 실제 앱 한글로 확인. [log26-12-08](log/log26-12-08.md) |
