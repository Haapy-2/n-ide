# NovelEditor

한국어 웹소설을 쓰기 위한 macOS 네이티브 집필 에디터. 회차마다 `.md` 파일 하나로 저장하고,
빠른 입력과 깨지지 않는 한글 조합, 잃어버리지 않는 원고를 가장 중요하게 여긴다.

> 현재 상태: **13-2단계(⌘D 여러 커서)까지 만듦**(실제 앱 확인 끝), 다음은 안정성 마무리 → 삽화(14-1) → 자료·플롯(15). 진행 상황과 알려진 문제는 [docs/PROGRESS.md](docs/PROGRESS.md), 전체 단계는 [docs/PLAN.md](docs/PLAN.md).

## 화면

"잘 만든 종이 원고"를 목표로 한 디자인([docs/DESIGN.md](docs/DESIGN.md)). 다크·라이트·기기 설정 테마를 고를 수 있다. 아래는 실제 앱을 검증용 더미 작품으로 띄워 찍은 것이다(2026-11-27). 메뉴·확인 창·설정 판까지 화면 86장과 찍으며 본 UI·UX 문제는 [docs/ui/README.md](docs/ui/README.md).

| 다크 | 라이트 |
|---|---|
| ![작업 공간 (다크)](docs/ui/workspace/workspace-dark.jpg) | ![작업 공간 (라이트)](docs/ui/workspace/workspace-light.jpg) |
| 작업 공간: 왼쪽 회차 목록(회차별 글자 수), 가운데 본문 | 같은 화면, 라이트 테마 |
| ![스냅샷 비교 (다크)](docs/ui/snapshots/snapshot-diff-dark.jpg) | ![스냅샷 비교 (라이트)](docs/ui/snapshots/snapshot-diff-light.jpg) |
| 스냅샷 판: 과거↔현재 두 칸 비교, 더한 문단은 초록 | 같은 화면, 라이트 테마 |
| ![작품 전체 검색](docs/ui/search/search-results-dark.jpg) | ![설정: 일반](docs/ui/settings/settings-general-top-light.jpg) |
| 작품 전체 검색(⇧⌘F): 회차별 결과와 전체 바꾸기 | 설정 › 일반: 테마, 목표, 스냅샷 |
| ![설정: 편집기](docs/ui/settings/settings-editor-top-dark.jpg) | ![작품 선택](docs/ui/picker/picker-dark.jpg) |
| 설정 › 편집기: 미리 보기와 글꼴·크기·간격·폭 | 작품 선택 창: 최근 작품, 새 작품, 다른 위치에서 열기 |

## 지금 되는 것

- 회차를 골라 쓰기: NSTextView 편집기, 한글 조합을 깨지 않는 입력, 1초 뒤 자동 저장(원자적 쓰기, 저장 순서 보장)
- 회차 관리: 추가, 이름 변경(여러 회차 한꺼번에 포함), 휴지통, 드래그로 순서 바꾸기, 묶음
- 다른 편집기에서 회차 파일을 고치면 다시 불러오거나 어느 쪽을 쓸지 묻기
- 글자 수(공백 포함·제외), 목표 진행률, 사이드바 글자 수
- 설정 창: 글꼴, 크기, 줄·문단 간격, 본문 폭, 커서 모양, 단축키 바꾸기
- 스냅샷: 자동·수동, 과거↔현재 두 칸 비교, 복원과 복원 취소
- 작품 전체 검색(⇧⌘F), 전체 바꾸기와 바꾼 자리만 되돌리기
- 같은 말 여러 커서(⌘D): 여러 자리에 한글을 동시에 입력, ⌘Z 한 번에 모두 되돌리기
- 저장이 실패해도 비상 백업을 남기고 다음 실행 때 되살리기

아직 없는 것: 집중 모드, 삽화, 자료·플롯 캔버스, 내보내기(PLAN 14~16단계, 19·20장).

## 빌드와 실행

필요한 것: macOS 27 이상, Xcode 27.2 이상.

| 하고 싶은 일 | 명령 |
|---|---|
| 빌드 | `Scripts/build.sh` |
| 빌드하고 앱 실행 | `Scripts/run.sh` |
| 테스트 전체 | `Scripts/test.sh` |
| 테스트 하나만 | `Scripts/test.sh ProjectModelTests` (뒤에 `/함수 이름`을 붙이면 그 하나) |
| 클라우드(리눅스)에서 NovelCore 테스트 | `Scripts/linux-test.sh` (앱 테스트·최종 확인은 맥에서) |
| 디자인 스냅샷 만들기 | `Scripts/snapshots.sh` |
| 성능 측정 표 | `Scripts/perf.sh` |
| 앱 실행 시간을 다른 커밋과 비교 | `Scripts/perf.sh --compare HEAD~1` (두 빌드를 번갈아 10번씩) |
| 남은 손 확인·다시 고친 비율·열린 버그 | `Scripts/health.sh` |
| 테스트 하나를 실패할 때까지 반복 | `REPEAT=50 Scripts/test.sh <이름>` |
| 충돌 보고서 모으기 | `Scripts/crash-reports.sh` |

Xcode에서 쓰려면 `NovelEditor.xcodeproj`를 열고 실행 버튼(⌘R)을 누른다.

## 폴더 지도

```
README.md            지금 이 파일
CLAUDE.md            Claude Code가 세션마다 읽는 핵심 규칙
NovelEditor.xcodeproj  Xcode 프로젝트
App/                 앱 소스: 화면(SwiftUI)과 편집기(AppKit)
  Picker/            작품 선택 창
  Workspace/         작업 공간 창 (사이드바, 편집 영역)
  Design/            설계 창 (자료·플롯, 작품마다 하나, ⌘2), 캔버스 저장기, 캔버스 칸·판·⌘Z 기록, 캔버스 메뉴
  Settings/          설정 창 (⌘,)
  Editor/            원고 편집기 (NSTextView)
  Images/            사이드바 그림 칸, 쓰인 회차 색인, 썸네일, 안 쓰는 그림 정리
  Documents/         사이드바 자료·플롯 칸(트리 목록, 이름 묻기)
  Export/            연재용 내보내기(회차 범위 창, 폴더·zip 쓰기)
  Project/           작품 만들기·열기, 최근 작품 목록, 비상 백업 되살리기
  Perf/              성능 측정용 갈고리 (perf.sh 전용)
  Snapshots/         스냅샷 판, 과거↔현재 두 칸 비교
  Search/            작품 전체 검색 패널(⇧⌘F), 전체 바꾸기, 되돌리기 창
  Shortcuts/         단축키 표(기본값), 사용자가 바꾼 단축키
  Theme/             색 토큰 이름, 줄 선택·마우스 올림 칸
  Resources/         글꼴(Fonts/), 색 값(Colors.xcassets), 앱 아이콘(Icons.xcassets)
Packages/NovelCore/  공통 로직 패키지(모델, 저장, 검색, 글자 수, 스냅샷), 테스트, 더미 작품 생성기
Tests/AppTests/      앱 쪽 테스트, 디자인 스냅샷
Scripts/             build.sh, run.sh, test.sh, linux-test.sh(클라우드 리눅스에서 NovelCore 테스트), snapshots.sh, perf.sh, check-comments.sh(이력형 주석 검사), health.sh(손 확인 수·다시 고친 비율·열린 버그 수),
                     crash-reports.sh(이 맥의 충돌 보고서 모으기), doc.sh(문서 한 장만 보기), fill-log-hashes.sh(작업 기록 커밋 해시 채우기), lib.sh(공통)
.claude/             settings.json(끌 플러그인·훅 연결), hooks/guard.sh(금지 규칙을 실제로 막는 훅:
                     force push·히스토리 다시 쓰기·새 브랜치·원격 바꾸기·원고 커밋·폴더 밖 쓰기(셸 명령 포함)),
                     hooks/after-compact.sh(대화 압축 뒤 PROGRESS 지금 하는 일·다음 할 일 다시 보여 줌), skills/: verify-noveleditor/(실제 앱을 띄워
                     조작·증명하는 검증 스킬), wrap-up/(단계 마무리: 테스트·기록·커밋),
                     hunt-bug/(버그 카드 → 실패하는 테스트 → 증거 → 고침), agents/reviewer.md(큰 단계 끝 읽기 전용 검토)
docs/                모든 문서 (log/ = 날짜별 작업 기록, ui/ = 실제 앱 화면 스크린샷, chats/ = 저장한 대화 원문)
build/               빌드 산출물과 임시 파일 (git 제외, 지워도 됨)
```

## 문서

- [docs/SPEC.md](docs/SPEC.md): 요구사항 원문
- [docs/PLAN.md](docs/PLAN.md): 단계별 계획, 세부 기준, 미결정 사항
- [docs/DESIGN.md](docs/DESIGN.md): 디자인 값과 결정
- [docs/PERFORMANCE.md](docs/PERFORMANCE.md): 성능과 UX 규칙
- [docs/PROGRESS.md](docs/PROGRESS.md): 지금 상태, 다음 할 일, 알려진 문제
- [docs/alpha-test-guide.md](docs/alpha-test-guide.md): 알파 테스트하는 분께 드리는 설치·사용 안내서
- [docs/HISTORY.md](docs/HISTORY.md): 지난 작업 한 줄 요약과 끝난 단계
- [docs/perf-history.md](docs/perf-history.md): 성능 측정 기록
- [docs/bugs.md](docs/bugs.md): 버그 장부(버그마다 카드 하나, 고치면 회귀 테스트 이름)
- [docs/impossible.md](docs/impossible.md): AI가 못 해낸 일 목록(새 모델이 나오면 다시 시켜 본다)
- [docs/checklist-manual.md](docs/checklist-manual.md): 사용자 손 확인 목록
- docs/design-snapshots/: 단계별 화면 스냅샷
- docs/mockups/: 디자인 시안(순수 HTML, 브라우저로 연다). `jieum.html` = "지음" 시안, `jieum-complete.html` = 23장 방향이 다 만들어진 완성 시안(구현 명세, 차이 목록 `jieum-complete-gaps.md`, PLAN 24장)
- [docs/ui/](docs/ui/README.md): 실제 앱 화면 스크린샷(영역별 폴더, 목록과 찍으며 본 UI·UX 문제)
- [docs/log/](docs/log/): 날짜별 작업 기록
