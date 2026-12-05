# 진행 상황

마지막 갱신: 2026-12-05 · 세션마다 읽는 문서라 "지금"만 둔다. 지난 일 [HISTORY.md](HISTORY.md), 이유·근거·에러 [log/](log/), 성능 기록 [perf-history.md](perf-history.md), 사용자 손 확인 [checklist-manual.md](checklist-manual.md), 단계 계획 [PLAN.md](PLAN.md).

## 지금 상태

- **만든 것**: 1~13단계, 회차 묶음, 안전 단계 1~5, 13-1(여러 회차 이름 바꾸기), 13-2(⌘D 여러 커서), 14-1 ②(NovelCore 그림 줄 `ImageLine`), 14-1 ③a(그림 표시·한 덩어리 규칙·깨진 링크 상자), 14-1 ③b(그림 넣기: 메뉴·붙여 넣기·끌어 놓기, 깨진 상자 메뉴), 14-1 ③-1a(사이드바 그림 칸 뼈대), 14-1 ③-1b(그림 칸 끌어 놓기·미리 보기), 14-1 ③-1c(그림 칸 오른쪽 클릭 메뉴). 사이드바 그림 칸(③-1) 끝. 14-1 ④(자르기·돌리기), 14-1 ⑤(안 쓰는 그림 정리·연재용 내보내기). 단계별 내용은 [HISTORY.md](HISTORY.md).
- **마지막 확인**(2026-11-29): 빌드 성공, 테스트 통과(NovelCore 342개·앱 398개, 건너뜀 18, 2026-11-30), NovelCore iOS 빌드 성공. 실제 앱 확인 목록(`docs/checklist-real-app.md`) 14항목 모두 통과. 흐름 끊김 8가지는 실제 앱에서 확인.
- **설계만 끝, 코드 없음**: 삽화 앱 쪽 남은 것(PLAN 19장, 14-1 ⑥), 자료·플롯(PLAN 20장, 15단계). 결정 30~41·52·53·55·56, 그 단계에서 물을 것은 미결정 42~47.
- **성능**: 마지막 `Scripts/perf.sh` 전체는 2026-12-05(사이드바 화살표 이동 뒤): 앱 실행 528.7ms 미달 → 바로 `--compare HEAD`로 번갈아 재니 471.8ms(앞 커밋 474.6ms)로 목표 안, 나머지 통과(키 입력 p95 1.2ms, 대기 메모리 90MB). [perf-history.md](perf-history.md). 그 전 사이드바 기본 카드 뒤에도 앱 실행 521.6ms 경계 미달(17단계), 대기 CPU 0.25% 미달은 번갈아 다시 재니 기기 부하.
- **사이드바 버그 셋 고침**(2026-12-05): 폭 제한 200~340 무시, 폭 조절 커서 없음, 끄는 동안 초록 신호등 튐(신호등 7pt 내리기 없앰). 사용자 확인 "둘 다 고쳐짐". [log26-12-05](log/log26-12-05.md)
- **성능 측정 미룸**(2026-12-05 사용자 "성능 측정은 미뤄", 다시 "하지마 미뤄"): 카드 사이드바 버튼 교체·구분선·여백·회차 줄 높이(28pt, 사이드바 줄 크기 small)·기본 폭 변경, 설계 창 d1~d4, 사이드바 버그 고침 뒤 `Scripts/perf.sh`를 안 돌렸다(d3 중 다시 "성능 측정은 하지마"). 사용자가 다시 말하기 전까지 미루고, 다음에 잴 때 이 변경도 함께 본다.
- **검증 도구 함정**: 실제 앱 실행과 `keys`는 샌드박스 밖에서. 한글 자판에서 컴퓨터 유스 `cmd+글자`는 키 코드 0. 사이드바 회차 줄 `app_click`은 회차를 바꾸지 않으니 회차 메뉴를 쓴다(클릭 자체를 확인하려면 전체 화면 제어). 백그라운드 `app_menu`는 붙여넣기를 거절해 전체 화면 제어로 편집 메뉴를 클릭한다. 클립보드는 AppKit(`swift -e`)으로 올린다(osascript는 비었음). 열기 창은 다른 프로세스라 글자를 못 친다. 백그라운드 `app_drag`로는 목록 끌기가 시작되지 않는다(전체 화면 제어로 천천히).
- **화면 스크린샷**: 실제 앱 화면 86장이 `docs/ui/` 영역별 폴더, 목록은 `docs/ui/README.md`. `docs/design-snapshots/`는 화면 밖에서 그린 그림이라 사이드바가 하얗다.

## 지금 하는 일

**ui-ux-pro-max 조사 뒤 접근성 보강(2026-12-05, 빌드 안 됨)**: 맥 없는 컨테이너에서 고쳐서 빌드·테스트를 못 했다. 다음 세션은 먼저 `Scripts/test.sh`(새 테스트 `EpisodeGroupingTests` step 3개·`ColorContrastTests`), 통과하면 [checklist-manual.md](checklist-manual.md) "접근성 보강". 바꾼 곳: NovelCore `EpisodeGrouping.step`, 회차 메뉴 위로/아래로 옮기기(`EpisodeCommands`·`ShortcutCommand`·`WorkspaceView.stepMove`·`ProjectModel.stepEpisode`), 자료 트리 우클릭(`DocumentShelfHost.siblingPlace`), VoiceOver 알림(`Toast.swift`·`StatusBar.swift`), 비교 화면 라벨(`DiffView.changeName`), 사이드바 동작 줄이기(`WorkspaceView.sidebarAnimation`), 잘린 제목(`App/Workspace/FullTitleHelp.swift`). 결정 61~64는 정해졌고 코드는 아직(64는 15-2d에 넣는다). PR #5로 main에 머지됨.

14-1 ⑥ 끝(2026-11-30): 삽화(14-1)는 ① ~ ⑥ 모두 끝. 지금은 **버그 가능성 더 찾아 고치기**(사용자 "알아서 버그 가능성 찾아서 고쳐"): 그림 바꾸기 대소문자, 읽을 수 없는 `project.json`, 휴지통으로 옮기는 사이 자동 저장이 파일을 다시 만들던 것(`EpisodeAutosaver.seal`), 열린 작품 폴더 이름을 바꾸면 옛 경로에 빈 작품 폴더가 다시 생기던 것은 고침. 저장·검색·외부 변경·그림 색인·스냅샷 정리는 읽었고 새로 찾은 것 없음. 남은 추정은 PLAN 18장 1번. 버그 찾기는 여기서 멈추고 **15-1 진행 중**(사용자 "플롯 만드는 작업도 해", 결정 58). 15-1a(형식 3)·15-1b(사이드바 자료·플롯 칸)·15-1c(자료 문서·플롯 메모를 회차와 같은 편집기·자동 저장기로 열어 쓰기, 파일 자리는 NovelCore `BodyLocations.swift`의 `ProjectStore.bodies`, 화면은 `WorkspaceView.openDocument`/`openBody`) 끝. **결정 59(2026-12-05): 자료·플롯은 집필 창과 따로 뜨는 "설계 창"으로**(PLAN 20장 0번, 시안 `docs/mockups/jieum.html` "나란히 보기"·"설계 창 · 자료 문서"). 그래서 칸 순서 설정(결정 31)은 필요 없어졌다. **14-2 지음 디자인 맞추기 끝**(2026-12-05, [mockups/jieum-gaps.md](mockups/jieum-gaps.md) A·B 모두 지움, 남은 C는 설계 창·집중 모드 단계 몫). **15-1d d1 끝**(2026-12-05: 빈 설계 창 `App/Design/DesignWindow.swift`, 윈도우 메뉴 ⌘1/⌘2 `App/WindowCommands.swift`, 집필 창이 닫히면 설계 창도 닫힘 `App/Workspace/OpenProjects.swift`). **d2 끝**(2026-12-05: 자료·플롯은 설계 창에서만, `WorkspaceView` 역할 `.design`, 자료 저장기 `ProjectModel.documentAutosaver`). **d3 끝**(2026-12-05: 창 위치·크기·사이드바 닫힘을 작품 폴더별로 기억 `App/Workspace/ProjectWindowMemory.swift`, `설계 창을 옆에 놓기` ⌥⌘2와 되돌리기 `ProjectWindowPlacement.swift`). **d4 끝**(2026-12-05: 설계 창 자료·플롯 트리를 끌어 순서 바꾸기·폴더 안팎으로, `DocumentTreeList.dropPlace`, NovelCore `DocumentTree.moving(_:to:in:)`). **15-1 끝.** **15-2a 끝**(2026-12-05: 캔버스 형식 NovelCore `CanvasFile.swift`·`CanvasObject.swift`, 읽기·쓰기·깨짐 처리 `CanvasStore.swift`, 기록은 결정 60 ⌘Z + 떠날 때 스냅샷). **15-2b 끝**(편집 연산 `CanvasEditing.swift`, 연결선 끝점 `CanvasGeometry.swift`). **15-2c 끝**(저장기 `App/Design/CanvasAutosaver.swift`: `open`·`edit`·`beginDrag/endDrag`·`leave`·`close`·`checkDisk`·충돌 고르기, `ProjectModel.canvasSaver`, 설계 창 닫힘·종료 때 저장과 떠날 때 스냅샷, NovelCore 조건부 쓰기 `writeCanvas(_:id:ifDiskIs:)`·`canvasOnDisk`·`CanvasSnapshots.swift`). 다음은 15-2d(PLAN 20장 8번 ② 나눔). (지난 순서: d1 빈 창·⌘1/⌘2·창 생애 → d2 자료·플롯 옮기기 → d3 위치 기억·옆에 놓기·사이드바 여닫기 → d4 끌어 옮기기, PLAN 20장 8번)(자료·플롯 칸과 자료 문서 편집을 설계 창으로 옮기기, ⌘1/⌘2, 창 생애·저장 대기·위치 기억, `설계 창을 옆에 놓기`). 자료 끌어 옮기기는 15-1d에서 함께. 그다음 큰 단계 **15-2**: 캔버스 데이터·카드·글 상자·연결선(PLAN 20장 8번 ②, `plot/<ID>.canvas.json`), 그 전에 캔버스 기록 방식(⌘Z+떠날 때 스냅샷, 결정 58에서 미룸)을 묻는다.

그림 코드 자리: 칸 `App/Images/ImagePanel.swift`, 메뉴·확인 창·칸에서 자르기 `ImagePanelHost.swift`, 모든 회차 바꾸기 `ImageSwap.swift`, 자르기·돌리기 창 `ImageEditSheet.swift`, 그리기·저장 `ImageEditRendering.swift`(메인 밖), 새 사본·이름 `ImageEditing.swift`, 색인 `ImageUsageIndex.swift`, 구역 틀 `App/Workspace/SidebarSections.swift`(`GeometryReader` 쓰지 말 것, `.layoutPriority`는 맨 바깥), 본문 메뉴 `App/Editor/ImageInsertion.swift`(`editImageMenuItems`), NovelCore `ImageUsage.swift`·`ImageEdit.swift`. 실제 앱 시험: 검증 작품 `images/`에 그림·회차에 그림 줄을 넣고 그 회차를 연다(앱이 먼저 연 회차는 파일을 나중에 넣으면 회색 상자). 칸 키보드·끌기·오른쪽 클릭·창 모서리 끌기는 전체 화면 제어로. 열기 창은 사이드바 n-ide → build → verify → run.

손 확인 거리: [checklist-manual.md](checklist-manual.md) "흐름 끊김 8가지"·"④ 자르기·돌리기"·"③-1a 그림 칸"·"⌥클릭 커서"·"미끄러지는 커서"·"③b".

## 다음 할 일

결정 30의 순서 중 남은 것:

0. 위 접근성 보강(main에 머지됨)을 맥에서 빌드·테스트한다. 결정 61(실패 토스트 남기기)·62(`모두 바꾸기` 확인 창 기본 버튼 `취소`)는 작아서 그다음 한 단계로, 64(캔버스 키보드·VoiceOver)는 15-2d 안에서, 63(빠른 이동 창 ⌘K)은 집중 모드(14단계) 뒤.
1. 15-2d: 설계 창 캔버스 칸. 플롯을 고르면 `model.canvasSaver.open(id)`, 다른 문서로 옮기면 `close()`(떠날 때 스냅샷은 저장기가 함). 카드·글 상자 만들기·옮기기(끄는 동안 `beginDrag`/`endDrag`)·글 쓰기는 `canvasSaver.edit { … }`로, ⌘Z는 호출 전 `canvas` 값을 보관해 `edit { $0 = 이전 }`. `isSwitching`(열고 닫는 중, 편집은 거절됨)이면 편집을 막아 보이고, `reloadCount`가 바뀌면 ⌘Z 기록을 비우고, `conflict`면 묻기(`keepAppVersion`/`useDiskVersion`), `readOnlyReason`이면 읽기 전용 안내, `opened`가 `.fromBackup`이나 `.loaded(repaired: true)`면 알림. 그리기는 ③ 실험 전 임시. PLAN 20장 4·5·8번.

아래 남은 일은 위 순서 어디에 넣을지 사용자가 정한다(정하기 전에 알아서 진행할 때는 위 1번부터):

- PLAN 18장 2번 흐름 끊김 중 남은 #4(돌아가기)·#8(문단 되살리기)·#10(글자 크기)·#11(갑자기 죽을 때 백업)·#12·#13(새 회차 이름 바로), 그리고 `바꿀 말` ↩ 두 번이면 확인 창 기본 버튼(`모두 바꾸기`)으로 바로 바뀌는 것(스냅샷·되돌리기는 있음). 미결정 29.
- 17장 중간 항목(6~10, 12)은 17단계 전에 한 단계로.
- 17단계: 앱 실행 시간(500ms 경계)을 구간별로 재고, 전체 바꾸기·모두 되돌리기가 perf.sh 안에서만 느린 까닭(PLAN 6장 20번 ⓓ)도 찾는다.
- [checklist-manual.md](checklist-manual.md)의 손 확인은 사용자가 한다.

## 알려진 문제

- perf.sh 안에서만 전체 바꾸기·모두 되돌리기가 2초, 앱 실행이 500ms 경계를 넘을 때가 있다(11-24 미달, 11-28 통과). 17단계.
- 확인 필요(2026-12-05, 검증 도구에서만 봤을 수 있음): `작품 전환…`으로 연 선택 창이 키 창이 되지 않아 ↩가 집필 창 본문으로 갔고, 집필 창을 닫은 뒤에는 선택 창 안 클릭·↩가 먹지 않았다(메뉴는 됨). 원래 코드(`열기` 버튼 있음)에서도 같았다. 손 확인 목록 14-2로 실제 사용에서 되는지 본다.
- 찾았지만 드물거나 확인이 필요해 남긴 버그는 PLAN 18장 1번.
- 창 실행 취소의 "전체 바꾸기"는 자기 바꾸기가 아니라 "가장 최근에 되돌릴 것이 남은 바꾸기"의 창을 연다(최근 것부터 규칙과 같아 그대로 둠).
- 디자인 스냅샷 `11-snapshot-panel`은 "지금" 시각으로 그려져 실행할 때마다 시각 글자만 바뀐다.
- 디자인 스냅샷은 창을 화면 밖에서 그려 **사이드바가 통째로 하얗게 찍힌다**. 사이드바는 실제 앱으로 확인한다(자동으로 찍으려면 화면 기록 권한이 필요해 보류).
- 설계 창(기본 900×700)에서 자료를 처음 열면 창이 1100×760으로 커진다(2026-12-05 실제 앱에서 두 번 재현, 편집기 이상 크기로 보임. 설정에 `NSWindow Frame design-AppWindow-1` = 1100×760이 저장돼 있었음). 나란히 놓기(반 화면 855pt)는 그대로 지켜진다. 원인은 아직 안 봄.
- 작품 폴더를 옮기거나 이름을 바꾸면 옛 경로의 창 기억(`projectWindows.<경로>`)이 설정에 남는다(동작 문제는 없음, 코드 검토 2026-12-05).
- 글자 수가 없는 옛 작품의 회차는 열기 전까지 사이드바 숫자가 비어 있다.

## 최근 끝낸 일

최근 다섯 줄만. 전체는 [HISTORY.md](HISTORY.md).

| 날짜 | 한 일 |
|---|---|
| 2026-12-05 | 사이드바 버그 고침: 폭 제한(200~340) 무시, 폭 조절 커서 없음, 끄는 동안 초록 신호등 튐(신호등 내리기 없앰). 실제 앱으로 주요 기능 확인. [log26-12-05](log/log26-12-05.md) |
| 2026-12-05 | 캔버스 저장기 버그 고침: 열고 닫는 사이 편집이 사라지던 것, 제 저장을 바깥 변경으로 보고 되돌리던 것, 충돌 뒤 상태가 "저장 중"에 멈추던 것, 같은 초 스냅샷 순서, 종료 때 충돌만 남으면 다른 안내, 종료 직전 창 위치. [log26-12-05](log/log26-12-05.md) |
| 2026-12-05 | 15-2c: 캔버스 저장 길. 끄는 동안 저장 안 함·끝나고 1초·최대 10초, 캔버스마다 저장 줄, 밖에서 바뀐 캔버스는 덮지 않고 다시 읽거나 충돌 스냅샷 뒤 고르기, 떠날 때(다른 플롯·창 닫기·종료) 바뀌었으면 스냅샷, 종료 때 저장 대기. [log26-12-05](log/log26-12-05.md) |
| 2026-12-05 | 코드 검토로 찾은 캔버스·창 배치 버그 고침: 고칠 때 줄줄이 붙은 선 남던 것, 새 종류 물체가 다시 저장되며 위치를 잃던 것, 선→선→선이 안 보이던 것, 함께 옮길 때 끝에서 간격 틀어지던 것, 저장마다 옛 캔버스 통째 해석, 창 크기 신호마다 설정 쓰기. [log26-12-05](log/log26-12-05.md) |
| 2026-12-05 | 15-2b: NovelCore 캔버스 편집 연산(만들기·옮기기·크기·글·잇기·지우기·앞뒤·묶기, 지우면 붙은 선까지 한 번에)과 연결선이 카드 가장자리에 닿는 끝점 계산(돌린 카드 포함). [log26-12-05](log/log26-12-05.md) |
