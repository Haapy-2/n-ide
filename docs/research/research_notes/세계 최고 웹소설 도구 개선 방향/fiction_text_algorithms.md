# 소설 원고 분석 알고리즘·한국어 처리·온디바이스 ML 기술 노트 (2026-12 기준)

조사일 2026-12-16. 범위: 퇴고·문체 분석, 한국어 처리, 설정집 이름 찾기, 맞춤법, 비교(diff)·스냅샷, 이야기 단위 분석, Apple 온디바이스 모델, 원고 안전(저장·동기화). 외부 라이브러리 금지 조건에서 될 일과 안 될 일을 가른다.

출처 표시: 링크는 웹 출처. **[로컬 실측]**은 이번 조사에서 이 Mac(macOS 27.3 빌드 26C5047e, Mac14,2 = MacBook Air M2, RAM 8 GB = 지음의 목표 기계)에서 작은 Swift 스크립트(scratchpad, `swiftc -O`)를 돌려 직접 잰 값이다. 웹 출처가 아니라 1차 실측이므로 다른 기계·OS에서는 다를 수 있다. **[정전]** = 널리 알려진 원 논문·공식 문서인데 이번 세션에서 다시 열어 보지는 않은 것.

## 1. 퇴고·문체 검사: 작가가 실제로 쓰는 검사와 계산법, 한국어 대응

### Takeaway
알고리즘이 분명하고 한국어로 옮길 수 있는 검사는 "가까운 거리 반복(echo)", "1,000자당 과다 사용 단어", "문장 길이 변화", "대사·지문 비율", "문장부호(쉼표·말줄임표) 밀도", "같은 어미 연속"이다. 모두 O(n) 한 번 훑기로 5,000자 회차에 수 ms 안에 끝난다. 영어 "sticky sentence(glue word)"는 영어 기능어 목록에 기댄 것이라 한국어로 그대로 옮기면 뜻이 없다. 번역투·피동 검출은 형식이 아니라 맥락으로 정해지므로 "오류"가 아니라 "살펴볼 곳" 표시로만 써야 한다.

### Cited Findings
- ProWritingAid Sticky Sentences: glue word = 영어에서 가장 흔한 약 200단어(인칭대명사 제외). 문서 전체 glue index 목표는 40%. 문장 안 glue word 비율이 60% 넘으면 sticky, 40~60%면 semi-sticky. 8단어 넘는 문장만 sticky, 15단어 넘는 문장만 semi-sticky로 판정 — [ProWritingAid Help: Sticky Sentences Report](https://help.prowritingaid.com/article/50-how-to-use-the-sticky-sentences-report). 다른 PWA 페이지·리뷰는 문턱값을 45%로 적어 버전마다 값이 바뀐 것으로 보인다 — [PWA 구 도움말](https://prowritingaid.com/art/347/How-to-use...-The-Sticky-Sentence-Report.aspx).
- PWA 스스로 "sticky 문장이 가끔 있는 것은 보통 괜찮다"고 적는다(검사는 경고가 아니라 경향 표시) — [ProWritingAid Help](https://help.prowritingaid.com/article/50-how-to-use-the-sticky-sentences-report).
- PWA Echoes/반복 구 검사: 일정 단어 거리 안에서 다시 쓰인 단어·구를 찾는다. 설정값은 "구의 최소 단어 수", "강조할 반복 사이 최대 글자 거리", "최소 구 길이", "최소 반복 횟수" — [ProWritingAid: find repeated phrases](https://prowritingaid.com/find-repeated-duplicate-phrases).
- Novelcrafter Codex 추적은 기본으로 대소문자 무시, 영어 복수형 자동 일치, "언급으로 세지 않을 구" 제외 목록을 둔다(오탐을 사용자가 끄는 장치가 핵심) — [Novelcrafter Docs: Codex tracking](https://www.novelcrafter.com/help/docs/codex/codex-tracking).
- 국립국어원 연구관 인터뷰: 피동을 지나치게 겹쳐 쓴 문장은 어색하고 능동문이 자연스럽다. '잊혀지다'는 이중 피동으로 부적절 — [GQ Korea 2016 인터뷰](https://www.gqkorea.co.kr/2016/06/12/%ED%96%88%EC%97%88%EC%97%88%EB%8B%A4%EB%8A%94-%ED%8B%80%EB%A6%B0-%ED%91%9C%EA%B8%B0%EC%9D%B8%EA%B0%80-%ED%95%9C%EA%B5%AD%EC%96%B4-%EB%AC%B8%EB%B2%95). 국립국어원 소식지 2022년 5월호에도 피동 표현 글이 있다 — [국립국어원 소식지 2022-5](https://www.korean.go.kr/nkview/news_pdf/2022_5.pdf).
- 번역투 문장 유형은 김순영 「영한 번역에 나타난 번역투 문장」(국립국어원 『새국어생활』 2012)이 다룬다 — [국립국어원 PDF](https://www.korean.go.kr/nkview/nklife/2012_1/22_0105.pdf).
- 번역체는 특정 형식만으로 정할 수 없고 맥락 속에서 정해진다(키워드 검출의 한계) — [나무위키 '번역체'(미러)](https://namu.moe/w/%EB%B2%88%EC%97%AD%EC%B2%B4). 위키라 2차 출처.
- [로컬 실측] Apple `NLTokenizer(unit: .sentence)`는 한국어 대사에서 따옴표 안을 잘못 끊는다: `"어. 미안."`을 `["어. ]["미안." ]`로 나누고, `…` 뒤에서는 끊지 않는다(`그는 대답하지 않았다… 비가 내렸다.`가 한 문장). 대사 단위 통계에는 자체 문장 분리기가 필요하다.

### Inferences
- 한국어 검사별 계산법(모두 Foundation만으로, 회차 하나 O(n)):
  - **같은 어미 연속**: 대사가 아닌 문장의 끝 어절에서 닫는 부호를 떼고 마지막 1~2음절("다", "었다", "했다", "였다")을 키로 삼아 같은 키가 3번 이상 이어지면 표시. 웹소설 지문 "~했다.~했다.~했다."를 바로 잡아낸다.
  - **가까운 반복(echo)**: 어절에서 조사를 뗀 어간(2장 참조)이나 2~3음절 n-gram을 키로, "마지막 위치" 해시맵을 두고 거리(예: 300자 안) 이내 재등장을 표시. 사용자 불용어·설정집 이름은 빼야 오탐이 준다(인물 이름은 반복이 정상).
  - **과다 사용 단어**: 회차·작품 전체 1,000자당 빈도를 작품 평균과 비교(부사 '정말·너무·매우·갑자기·천천히', '그녀', 의성·의태어 등). 기준선은 "그 작가의 다른 회차"가 가장 공정하다.
  - **문장 길이**: 문장당 글자 수의 평균·표준편차·변동계수, 긴 문장(예: 80자↑) 연속, 짧은 문장만 이어지는 단조 구간. Hemingway식 "긴 문장 색칠"은 한국어에서도 그대로 쓸 수 있다.
  - **대사·지문 비율**: 따옴표(“” "" 「」『』) 안 글자 비율을 회차마다. 모바일 웹소설에서 템포 지표로 쓸 만하다.
  - **문장부호 밀도**: 쉼표, 말줄임표(`...`, `……`, `…` 정규화), 느낌표·물음표 연속, 대시를 1,000자당으로.
  - **번역투·피동 힌트**: 닫힌 목록 정규식 — `에 있어서`, `에 의해(서)`, `에 대해(서)`, `(으)로부터`, 문장 끝 `~(하)는 것이다`, `을/를 가지고 있다`, `~되어지다/~지게 되다/잊혀지다`(이중 피동), `~중이었다`, `~적(的)` 밀도, `많은 ~들`. `-이/히/리/기-` 피동은 사전 없이 판별 불가라 `되다/받다/당하다/-어지다`만 문자열로 잡는다. 오탐이 많으므로 기본 꺼짐 + 항목별 끄기 + "왜 표시됐는지" 한 줄 설명.
- 이런 표시는 글 쓰는 중(조합 중)이 아니라 "퇴고 보기"를 켰을 때만 그리는 게 IME 규칙과 집중 모두에 맞다.

### Gaps
- 작가들이 PWA·AutoCrit의 어떤 보고서를 가장 많이 쓰는지 사용 통계는 공개된 것을 찾지 못했다.
- Hemingway Editor 가독성 점수(ARI 기반이라는 말이 흔함)와 AutoCrit 계산식은 이번에 확인하지 못했다.
- 한국 웹소설의 대사 비율·문장 길이 "보통값"에 대한 공개 통계를 찾지 못했다(작품 안 비교만 권장하는 이유).
- 국립국어원의 번역투 목록 원자료(공공언어 바로 쓰기 등)는 직접 열어 보지 못했다.

## 2. 한국어 처리 온디바이스: Apple NaturalLanguage vs 순수 알고리즘 vs 형태소 분석기

### Takeaway
macOS 27에서도 Apple NaturalLanguage는 한국어에 대해 언어 판별과 띄어쓰기 단위(어절) 토큰화만 준다. 품사·원형·개체명·감성·정적 임베딩은 한국어에서 동작하지 않고, 문맥 임베딩(NLContextualEmbedding, CJK 모델)만 쓸 수 있다. 그래서 한국어 처리는 유니코드 음절 산술(자모 분해·초성·받침)과 조사 목록 기반 휴리스틱으로 직접 짜야 하고, 이게 설정집처럼 "이름을 미리 아는" 문제에는 충분히 정확하다. Kiwi 같은 분석기는 라이선스상 가능해졌지만 외부 라이브러리·메모리 조건에 걸린다.

### Cited Findings
- Apple `NLLanguage`에 한국어 상수가 있다(프레임워크 전반 지원 언어) — [Apple Docs: NLLanguage](https://developer.apple.com/documentation/naturallanguage/nllanguage.md).
- [로컬 실측, macOS 27.3] `NLLanguageRecognizer` → `ko` 정확. `NLTokenizer(.word)` 결과 `민준이가|문을|열었다|서연은|…|서울역에서|삼성전자|직원을|만났다고|말했다` — 조사·어미가 붙은 어절 단위, 형태소 분리 없음.
- [로컬 실측] `NLTagger.availableTagSchemes(for: .word, language: .korean)` = `Language, Script, TokenType`뿐. `lexicalClass`는 모든 어절에 `OtherWord`, `lemma`는 nil, `nameType`은 모두 `Other`(민준·서연·서울역·삼성전자 모두 놓침). 문단 단위 `sentimentScore`도 한국어 미지원(`Other`).
- [로컬 실측] `NLEmbedding.wordEmbedding(for: .korean)`, `sentenceEmbedding(for: .korean)` 모두 nil. 반면 `NLContextualEmbedding(language: .korean)`은 있음: 차원 512, `maximumSequenceLength` 256, 스크립트 Hans/Hant/Jpan/Kore(한중일 공용 모델), 자산 내려받음 상태.
- 개발자 포럼에 `NLEmbedding.wordEmbedding(for: .korean)` 사용 예가 올라와 있다 — [Apple Developer Forums 749109](https://developer.apple.com/forums/thread/749109). 로컬 실측에서는 nil이라 서로 어긋난다(예제가 nil 처리 경로일 수 있음).
- 한글 음절 산술: 음절 = 0xAC00 + (초성×21 + 중성)×28 + 종성, 음절 11,172개, NFD로 조합형 자모 분해 — [정전] [Unicode Standard ch.3 §3.12 Conjoining Jamo Behavior](https://www.unicode.org/versions/latest/ch03.pdf).
- [로컬 실측] `"민준이가".decomposedStringWithCanonicalMapping` → `1106 1175 11AB 110C 116E 11AB 110B 1175 1100 1161`(자모 10개), 초성 = (code−0xAC00)/588 → `ㅁㅈㅇㄱ`, `준`의 종성 index = 4(ㄴ, 받침 있음 → 이/은/을 쪽).
- Kiwi: 현재 Apache 2.0(0.23.2 이하는 LGPL), C++17, 기본 모델 "LM Size 34.19 MB", "Mem Usage 278 MB", 로딩 982 ms, 줄당 약 1.9 ms, 정확도 웹 텍스트 약 87%·문어 약 94%, 오타 교정(0.13.0+), 조사마다 따로 품사(JKS·JKO·JKG·JKB·JKV…). Swift 바인딩은 "제공 예정" — [GitHub bab2min/Kiwi](https://github.com/bab2min/Kiwi).
- 2014년 비교 표에서 MeCab-ko는 GPL v2/LGPL/BSD, KOMORAN은 별도 라이선스 — [한글 및 한국어 정보처리 학술대회 2014](https://www.koreascience.kr/article/CFKO201408355727285.pdf)(오래된 표, 현재 조건은 저장소 확인 필요).
- KoNLPy 비교 글: Komoran은 품사 정확도 높고 빠른 편, MeCab은 매우 빠르나 설치 복잡, Kiwi는 신조어·구어체에 강함(수치 없음) — [WikiDocs KoNLPy 비교](https://wikidocs.net/302542).

### Inferences
- **조사 떼기 휴리스틱**(설정집·반복 검사 공용): 어절 끝에서 닫힌 조사 목록(약 50개, 겹조사 `에게서는·으로부터·까지도·에서만` 포함)을 가장 긴 것부터 맞춰 본다. 받침(종성 index)으로 `이/가, 은/는, 을/를, 과/와, 아/야, 으로/로(ㄹ받침은 로)` 짝이 맞는지 확인해 오탐을 줄인다. 받침 있는 이름 뒤 애칭 접사 `이`(민준이·민준이가·민준이는)는 "이름 + 선택적 이 + 조사"로 허용한다.
- 설정집 문제는 "모르는 개체 찾기(NER)"가 아니라 "아는 이름 찾기"라서, 사전(이름 목록) 우선 매칭 + 허용 뒤붙이 검사만으로 형태소 분석기 없이 높은 정밀도가 나온다. 이름 끝 음절이 조사와 같은 경우(하은·지은)도 이름을 먼저 맞추면 문제없다.
- **초성 검색**: 이름마다 초성 문자열을 미리 만들어 두고 입력이 모두 호환 자모 자음이면 초성끼리 비교. 이름 수백 개는 즉시.
- **이름 오타 찾기**: NFD 자모열 Levenshtein 거리 1~2로 "설정집 이름과 거의 같지만 다른" 어간(민쥰·서현 vs 서연)을 표시. 어절 수만 개 × 이름 수백 개를 다 비교하지 말고 길이·첫 초성으로 먼저 거른다.
- `NLContextualEmbedding`(512차원, 256토큰 한도)은 문장 유사도용으로 학습된 모델이 아니라 의미 검색 품질을 장담할 수 없고 비용이 크다. 우선순위 낮음.
- Kiwi 재구현: 라이선스는 이제 허용되지만 34 MB 모델 + 278 MB 메모리 + C++ 코드라 "외부 라이브러리 금지"와 8 GB 조건 모두에 걸린다. Swift 이식은 학생 1인이 수개월 걸릴 일. 권장하지 않는다.

### Gaps
- Khaiii(카카오)의 크기·라이선스, mecab-ko-dic 사전 크기는 이번에 확인하지 못했다.
- `NLContextualEmbedding` 한국어 품질(유사도 과제) 평가 자료를 찾지 못했다.
- Apple이 한국어 품사·원형 태깅을 넣을 계획이 있는지는 알 수 없다.

## 3. 설정집 다중 이름 찾기: Aho–Corasick vs 이름별 검색 vs 색인, 편집 중 위치 유지

### Takeaway
이름 300개 × 500만 자에서 Aho–Corasick 한 번 훑기는 이 8 GB M2에서 117 ms, 회차 하나(5,000자)는 0.12 ms였다. 이름마다 따로 찾으면 약 11초로 약 90배 느리고, 정규식 OR 묶음은 약 0.6초였다. 회차 전체를 다시 훑는 비용이 0.1 ms 수준이라 접미사 배열·n-gram 색인·편집 차분 추적 같은 증분 색인은 필요 없다. "멈춘 뒤 현재 회차 전체 재검사 + 다른 회차는 파일 수정 시각 기준 캐시"가 가장 단순하고 충분하다.

### Cited Findings
- Aho–Corasick: 패턴 전체로 실패 링크가 있는 오토마톤을 만들어 본문을 한 번 훑는다. 시간 O(본문 길이 + 패턴 길이 합 + 일치 수) — [정전] [Aho & Corasick 1975, CACM](https://dl.acm.org/doi/10.1145/360825.360855).
- Novelcrafter Codex: 항목 이름과 별칭을 원고·계획·스니펫에서 밑줄 긋고, 머리말에 언급 수를 세며, 언급 탭에서 원고·장면 요약·다른 항목·스니펫·채팅으로 나눠 보여 준다. 기본 대소문자 무시, 제외 목록 제공 — [Novelcrafter Docs: Codex tracking](https://www.novelcrafter.com/help/docs/codex/codex-tracking).
- [로컬 실측, `swiftc -O`] 무작위 한글 음절로 만든 5,000,010자 텍스트, 2~4음절 이름 300개(뒤에 조사 무작위), 총 108,696건 일치:
  - 이름마다 `NSString.range(of:options:.literal)` 반복: **10,923 ms**
  - 300개 이름 OR 묶음 `NSRegularExpression`: **594 ms**
  - 단순 Aho–Corasick(UTF-16 단위, 상태마다 Dictionary 전이, 상태 897개): 생성 **0.2 ms**, 훑기 **117 ms**, 결과 개수 셋 다 일치
  - 5,000자 회차 하나 AC 훑기: **0.117 ms**
  - 프로세스 최대 RSS 약 74 MB(본문 사본 여러 개 포함)
  - 주의: 무작위 음절 본문이라 실제 원고와 분포가 다르다. 절대값보다 상대 차이를 볼 것.

### Inferences
- **엔진**: NovelCore(Foundation만)에 UTF-16 Aho–Corasick 하나. 이름·별칭 수백 개면 상태 1천 개 안팎이라 설정집이 바뀔 때마다 통째로 다시 만들어도 1 ms 미만. 일치는 "가장 왼쪽·가장 긴 것"을 택해(예: `서연` vs `서연화`) 겹침을 푼다.
- **한국어 경계 규칙**: 왼쪽은 글 시작·공백·문장부호·따옴표일 때만 인정. 오른쪽은 (a) 경계, (b) 허용 뒤붙이(2장 조사 목록 + 애칭 `이` + 호칭 `아/야/님/씨/군/양`)일 때 "확실", 그 밖(예: 이름 `하늘`이 `하늘색`에)은 "불확실"로 따로 센다. 이름별 제외 목록(Novelcrafter식)을 둔다.
- **편집 중 위치 유지**: 텍스트 저장소 속성으로 밑줄을 넣으면 편집 때 자동으로 따라 움직이지만, 조합 중 저장소를 건드리면 안 된다는 규칙과 부딪힌다. TextKit 1이면 `NSLayoutManager`의 임시 속성(temporary attribute: 저장소·실행 취소·저장에 들어가지 않는 그리기 전용 속성)을 쓰고, `hasMarkedText`가 false가 된 뒤 짧은 대기(예: 300~500 ms) 다음에 현재 회차를 다시 훑어 통째로 갈아 끼우는 편이 범위 추적 코드보다 안전하다. 재검사가 0.1 ms라 가능하다. [정전] [NSLayoutManager.addTemporaryAttribute](https://developer.apple.com/documentation/appkit/nslayoutmanager/addtemporaryattribute(_:value:forcharacterrange:))
- **작품 전체 회차별 언급 수**: 프로젝트 열기는 project.json만 읽어야 하므로, 백그라운드에서 회차 파일을 하나씩 읽어 세고 결과를 캐시 파일(회차별 수정 시각·크기 + 이름별 개수)로 둔다. 다음부터는 바뀐 회차만 다시 센다. 500만 자 본문 훑기는 0.1초대라 비용은 디스크 읽기가 대부분.
- 접미사 배열(만들기 O(n log n), 글자당 4~8바이트 → 500만 자에 20~40 MB)이나 n-gram 색인은 "아무 문자열 검색"용이고 이미 프로젝트 검색이 있으므로 이 기능엔 과하다.

### Gaps
- `NSLayoutManager` 임시 속성이 편집 때 범위를 어떻게 조정하는지(이동 vs 무효화)는 이번에 확인하지 못했다. 그래서 위에서 "통째로 다시 그리기"를 권했다.
- 실제 한국어 원고(무작위 음절이 아닌)로 오탐률을 잰 자료는 없다. 더미 프로젝트로 직접 재야 한다.

## 4. 한국어 맞춤법·띄어쓰기 교정: 규칙·통계·신경망, 오프라인 가능성, 공개 검사기 제약

### Takeaway
완전 오프라인 + 외부 라이브러리 없음 조건에서 쓸 수 있는 것은 (1) macOS 내장 한국어 맞춤법 검사(NSTextView에 공짜로 붙지만 약함), (2) "자주 틀리는 말" 정확 일치 규칙 사전, (3) 의존명사 띄어쓰기 같은 좁은 규칙, (4) Apple 온디바이스 모델에 문단 단위로 "제안"을 받는 것이다. 부산대(바른한글) 검사기는 웹 무료 이용만 분명하고 API는 별도 구매 문의이며 자동 대량 호출은 막혀 있어, 오프라인 원칙에도 맞지 않는다.

### Cited Findings
- 부산대·나라인포테크 검사기는 무료로 쓸 수 있는 웹 서비스로 소개된다 — [요즘IT 인터뷰](https://yozm.wishket.com/magazine/detail/3087).
- 과도한 요청으로 AWS 비용이 늘지 않게 일정 수준 이상 접근이 생기면 자동 정지되도록 되어 있었고, 한 업체의 대량 접근으로 장애가 나자 바른한글이 내용증명을 보냈다 — [비즈한국](https://bizhankook.com/articles/pusan-spell-checker-data-scraping.html).
- 온라인 API는 시범 서비스 안내가 있고 키는 구매 문의 연락처로 따로 요청한다(Obsidian 플러그인 안내) — [Korean Grammar Assistant 플러그인](https://community.obsidian.md/plugins/korean-grammar-assistant). GitHub의 speller-api는 개인이 만든 비공식 래퍼 — [jhaemin/speller-api](https://github.com/jhaemin/speller-api).
- PyKoSpacing(딥러닝): 세종 구어체 말뭉치(1M) 테스트셋 정확도 97.1%(제작자 보고), 영문자가 섞이면 문제 생길 수 있음 — [GitHub PyKoSpacing](https://www.github.com/haven-jeon/PyKoSpacing). soyspacing은 1.0.0부터 미완성 CRF를 빼고 휴리스틱만 제공 — [PyPI soyspacing](https://pypi.org/project/soyspacing/). KorSEC은 확률 모델, pip 모델은 용량 문제로 축소판 — [PyPI korsec](https://pypi.org/project/korsec).
- Kiwi는 간단한 오타 자가 교정(0.13.0+), 오타 교정 시 평균 정확도 0.854→0.892 — [GitHub Kiwi](https://github.com/bab2min/Kiwi).
- [로컬 실측, macOS 27.3 `NSSpellChecker`] 사용 가능 언어에 `ko` 있음. 결과: `됬다` → 잡음, 제안 `됐다, 됫다` / `웬지` → 잡았지만 제안 `운지, 원지, 엔지`(정답 `왠지` 없음) / `어의없는`(→어이없는), `금새`(→금세), `할수있다`(→할 수 있다) → 못 잡음.

### Inferences
- 신경망 띄어쓰기·교정 모델(PyKoSpacing 등)은 Python/TensorFlow라 묶을 수 없다. Core ML로 직접 학습·변환하는 길은 이론상 있으나 학습 데이터·모델 관리가 학생 1인 범위를 넘는다.
- 현실적인 조합: (a) 설정에서 "맞춤법 밑줄" 켜기(NSTextView 연속 맞춤법 검사, 비용 0, 조합 중 동작은 시스템이 처리), (b) 웹소설 작가가 자주 틀리는 표현 수백 개 정확 일치 사전(됬/됐, 되/돼, 안/않, 왠지/웬, 금세, 어이없다, 며칠, 할게, 로서/로써, 설거지, 희한하다…) — 정밀도가 매우 높고 O(n)이라 3장 Aho–Corasick 엔진을 그대로 재사용, (c) 의존명사 띄어쓰기(`할수`, `할것`, `한적`, `할줄`, `할만큼`) 좁은 규칙, (d) 선택한 문단만 온디바이스 모델로 "교정안 + 차이 표시"(수락은 사용자). (d)의 한국어 맞춤법 품질은 확인되지 않았다.
- 오프라인 원칙상 부산대 API는 넣지 않는 게 맞다. 넣더라도 원고 본문이 외부로 나가므로 명시적 동의가 필요하다.

### Gaps
- 바른한글 API의 가격·상업 이용 약관 원문은 찾지 못했다.
- Apple 온디바이스 모델의 한국어 맞춤법·띄어쓰기 교정 정확도 평가는 공개 자료가 없다(직접 시험 필요).
- macOS 내장 한국어 맞춤법 사전의 범위·출처는 문서화되어 있지 않다(실측 6문장뿐).

## 5. 비교(diff) 알고리즘과 스냅샷 저장 방식

### Takeaway
Myers, histogram, patience는 대부분 같은 결과를 내고 차이는 코드 가독성에서 주로 난다. 한국어 산문은 "문단 단위 비교 → 바뀐 문단 쌍만 글자(음절) 단위 비교 → 아주 짧은 같은 조각 합치기"의 2단계가 가장 읽기 좋다. 어절 단위 비교는 조사 하나만 바뀌어도 어절 전체가 바뀐 것으로 보여 거칠다. 스냅샷은 회차가 작아(약 15 KB) 차분(delta) 사슬보다 "회차별 전체 사본 + 같은 내용 중복 제거"가 안전하고 단순하다.

### Cited Findings
- Git의 diff 알고리즘은 Myers(기본)·Minimal·Patience·Histogram 네 가지. 코드 변경에서는 Histogram이 62.6% 파일에서 더 나았고 Myers는 16.9%. 코드가 아닌 변경에서는 둘 다 비슷한 품질 — [Nugroho, Hata, Matsumoto, "How different are different diff algorithms in Git?" (EMSE 2019)](https://arxiv.org/abs/1902.02467v4).
- 같은 연구 요약: 저장소에 따라 diff의 92.4%~98.6%가 Myers와 histogram에서 똑같다 — [git 메일링 리스트 요약](https://lore.kernel.org/git/CABPp-BFnCzWH6Aai0ZYv1fR7GMfXqiAE3n8q1Gcrhh-Zv_wTjA@mail.gmail.com/).
- Stefan Beller 실험(패치 약 5,500개): Myers vs Histogram = 같음 5,255 / 조금 다름 294 / 완전히 다름 8 — [git 메일링 리스트 2018](https://lore.kernel.org/git/20180810001010.58870-1-sbeller@google.com/).
- Histogram과 Patience는 대부분 비슷하나, 빈 줄을 기준점으로 너무 쉽게 잡아 헷갈리는 결과를 낼 때가 있다 — [arXiv 2507.22071 (2025)](https://arxiv.org/pdf/2507.22071).
- Myers: 시간 O(ND)(N = 길이 합, D = 편집 거리), 선형 공간 변형 있음 — [정전] [Myers 1986, "An O(ND) Difference Algorithm and Its Variations"](http://www.xmailserver.org/diff2.pdf).
- Swift 표준 라이브러리의 `difference(from:)`/`CollectionDifference`(SE-0240, Swift 5.1 = macOS 10.15+)는 Foundation 없이도 쓸 수 있는 순서 있는 컬렉션 비교 — [정전] [SE-0240 Ordered Collection Diffing](https://github.com/apple/swift-evolution/blob/main/proposals/0240-ordered-collection-diffing.md).

### Inferences
- 2단계 비교 비용: 회차 5,000자에서 문단 수십 개 비교는 무시할 수준. 바뀐 문단 쌍의 글자 단위 Myers는 D가 작으면 마이크로초~ms. 통째로 다시 쓴 회차(D≈N)라도 O(ND) ≈ 2,500만 단계 수준이라 백그라운드에서 100 ms 안팎으로 예상(실측 아님). 시간 한도를 두고 넘으면 문단 단위로만 보여 주면 된다.
- "의미 정리(semantic cleanup)": 바뀐 곳 사이에 1~2글자만 같은 조각이 끼면 한 덩어리로 합쳐야 한국어가 "가-나-다 조각 난" 모양이 안 된다.
- 스냅샷 크기: 한글 음절은 UTF-8로 3바이트라 5,000자 회차 ≈ 15 KB. 300화 × 회차당 스냅샷 100개를 전부 전체 사본으로 두면 약 450 MB가 되므로, 내용 해시(Foundation만 쓰려면 직접 구현한 FNV-1a 64 등, CryptoKit은 NovelCore 규칙 밖)로 같은 내용은 한 번만 저장하고, 오래된 스냅샷은 압축(`NSData.compressed(using: .lzfse)`, macOS 10.15+/iOS 13+ Foundation, [정전])하는 정도가 적당하다.
- 차분 사슬(델타)은 중간 하나가 깨지면 뒤가 다 깨진다. "본문 파일은 절대 지우지 않는다"는 원칙과도 전체 사본이 맞다.

### Gaps
- 한국어 산문에서 글자 단위 vs 어절 단위 diff를 작가가 어떻게 느끼는지 비교한 연구는 찾지 못했다.
- 한국어 텍스트의 LZFSE 압축률 실측은 하지 않았다.

## 6. 이야기 단위 분석: 감정 곡선, 인물 네트워크, 대사 화자, 장면·속도, 복선·시간선, "지난 이야기"

### Takeaway
작가에게 보여 줄 만큼 믿을 수 있는 것은 사용자가 정한 데이터(설정집 이름, 장면 구분자, 사용자가 단 복선 태그)에서 결정적으로 나오는 통계다: 회차별 등장 횟수·첫/마지막 등장, 동시 등장 표, 대사 비율·문장 길이 추이, "N화째 안 나온 인물", "아직 회수 안 한 복선 목록". LLM 요약("지난 이야기")은 사용자가 확인하는 초안으로는 쓸 만하다. 한국어 감정 곡선, 자동 대사 화자 판별, 자동 복선·시간선 모순 탐지는 영어 최신 연구에서도 정확도가 낮거나 한국어 도구가 없어 지금은 장식에 가깝다.

### Cited Findings
- Reagan 외(EPJ Data Science 2016): 프로젝트 구텐베르크 소설 중 걸러낸 1,327편의 감정 곡선을 분류해 기본 모양 6개를 찾음. 행렬 분해·지도학습·비지도학습 세 방법으로 따로 확인. 각 모양에 가까운 작품의 다운로드 수를 보면 특정 곡선이 더 성공 — [arXiv 1606.07772v3](https://arxiv.org/abs/1606.07772v3). 감정은 10,000단어 창을 밀며 계산했고, 여러 곡선이 섞이지 않게 짧은 책으로 제한 — [EPJ Data Science 논문](https://link.springer.com/10.1140/epjds/s13688-016-0093-1). (6개 모양의 이름 — rags to riches, tragedy, man in a hole, Icarus, Cinderella, Oedipus — 은 논문 본문에 있는 것으로 알려져 있으나 이번에 본문에서 다시 확인하지는 못함.)
- [로컬 실측] Apple `NLTagger` 감성 점수(`sentimentScore`)는 한국어에서 사용 불가(`Other` 반환). 즉 한국어 감정 곡선은 감성 사전을 직접 넣거나 LLM 채점이 필요.
- 대사 화자 판별: BookNLP 기본 파이프라인은 PDNC 소설 말뭉치에서 정확도 0.42, 고유 인물로 풀리는 언급만 후보로 주면 0.61, PDNC로 다시 학습하면 0.78. "최신 모델도 인물 식별과 상호참조가 여전히 꽤 나빠 화자 판별을 막는다" — [Vishnubhotla 외, ACL 2023 "Improving Automatic Quotation Attribution in Literary Novels"](https://arxiv.org/abs/2307.03734). 데이터셋 — [PDNC](https://arxiv.org/pdf/2204.05836). 후속 preprint(arXiv 2608.02359)는 CoNLL F1이 약 10점 올랐다고 주장하나 검증하지 못함 — [arXiv 2608.02359](https://arxiv.org/pdf/2608.02359).
- Novelcrafter Progressions는 한 항목이 이야기 시점마다 다른 상태를 갖게 하는 기능이라고 3자 자료가 설명(공식 문서로 확인 못 함) — [Jenova 3자 정리](https://www.jenova.ai/en/resources/which-ai-novel-writing-assistant-remembers-character-arcs-timelines-and-worldbuilding-best).

### Inferences
- **신뢰도 높음(결정적·싸다)**: 3장 언급 엔진 결과로 (a) 인물별 회차 등장 막대·첫/마지막 등장, (b) 동시 등장 행렬(같은 회차/같은 장면/같은 문단 단위, 이름 n개면 n² 칸 — 300명이라도 9만 칸, 즉시), (c) "주요 인물이 15화째 미등장" 알림, (d) 장면 수(웹소설 구분자 `***`, `◆`, `---`, 빈 줄 여러 개 규칙), (e) 대사 비율·평균 문장 길이·회차 글자 수 추이 그래프. 대명사(그/그녀)는 세지 않으므로 "이름이 직접 나온 횟수"라고 정직하게 적어야 한다.
- **사용자가 직접 다는 것이 정답인 것**: 복선·떡밥 추적(본문 구간에 "복선" 표시 → "심은 지 N화, 아직 회수 안 함" 목록), 시간선(회차에 작중 날짜 메모). 자동 탐지는 오탐·누락이 많아 신뢰를 잃는다.
- **LLM 보조(초안, 사용자 확인)**: 회차 요약·"지난 이야기"(7장 실측 약 4~5초/회차), 설정집 후보 이름 뽑기, 선택한 인물에 대한 "이전 회차에서 말한 설정" 질문. 
- **현재 장식에 가까움**: 한국어 감정 곡선 — 회차 하나(5,000자, 어절 약 1,100~1,300개 추정)가 Reagan의 10,000단어 창보다 훨씬 작아 회차 단위 곡선은 잡음이 크고, 한국어 감성 수단이 없다. 자동 대사 화자 판별 — 영어 최고 성능도 0.78이고 한국어 데이터는 없다.

### Gaps
- 한국어 소설·웹소설 대상 감정 곡선, 화자 판별, 장면 분할 연구는 이번 조사에서 찾지 못했다(KNU 한국어 감성사전 같은 자원은 확인 안 함).
- 감정 곡선 시각화가 실제로 작가의 퇴고를 돕는다는 사용자 연구는 찾지 못했다.

## 7. 온디바이스 LLM: Apple Foundation Models, Writing Tools

### Takeaway
이 Mac(M2, 8 GB, macOS 27.3)에서 Foundation Models 온디바이스 모델은 사용 가능하고 한국어(ko-KR)를 지원하며 문맥 창은 8,192토큰(입력+출력 공용)이다. 한국어는 토큰당 약 1.7자라 5,000자 회차가 약 2,900토큰, 문맥 창 전체로는 약 1만 4천 자(약 2.8화)까지다. 회차 요약 약 4~5초, 문단에서 인물·장소 구조화 추출 약 1.5초였고, 앱 프로세스 메모리는 약 16 MB로 모델은 시스템 프로세스에서 돈다. 작품 전체를 넣는 건 불가능하므로 "설정집 색인으로 관련 회차 고르기 + 회차 요약 캐시" 구조가 필수다. Writing Tools는 TextKit 1 편집기에서 패널형(제한) 경험만 무료로 얻는다.

### Cited Findings
- 온디바이스 모델: 약 30억 매개변수, 디코더 가중치 2비트(QAT), 임베딩 4비트, KV 캐시 8비트, KV 캐시 공유로 KV 메모리 37.5% 절감, 토크나이저 어휘 10만→15만, "15개 언어 지원 설계"(한국어 포함 PFIGSCJK 묶음). `@Generable` 타입은 OS 데몬에서 제약 디코딩·추측 디코딩으로 형식을 보장. `Tool` 프로토콜로 도구 호출 — [Apple ML Research: Foundation Models 2025 updates](https://machinelearning.apple.com/research/apple-foundation-models-2025-updates).
- Apple Intelligence 한국어는 iOS 18.4/macOS Sequoia 15.4(2025-03-31)부터 — [Apple Newsroom 2025-03](https://www.apple.com/newsroom/2025/03/apple-intelligence-features-expand-to-new-languages-and-regions-today/).
- Apple Intelligence는 시스템 언어가 아니라 Siri 언어 설정을 따른다. `supportsLocale(_:)`로 확인, 모델이 내려받아져 있지 않으면 쓸 수 없음 — [Apple Developer Forums 805378](https://developer.apple.com/forums/thread/805378).
- WWDC26(“2027 릴리스”, iOS/macOS 27): `contextSize`·`tokenCount(for:)`(iOS 26.4부터), 예제 주석 `// 8192`; Private Cloud Compute 모델 `PrivateCloudComputeLanguageModel`은 32,000토큰·추론 단계 선택, 별도 entitlement 필요, 첫 다운로드 200만 미만 개발자는 클라우드 비용 없음, 사용자별 일일 한도(클라우드라 오프라인 아님); 온디바이스 모델에 이미지 입력; `LanguageModel` 프로토콜; Spotlight 기반 로컬 RAG 시스템 도구; `usage` 토큰 집계; macOS 27 `fm` 명령줄 도구; 프레임워크 핵심 오픈소스화; 가드레일 오탐 26.4·27에서 감소 — [WWDC26 "What's new in the Foundation Models framework"](https://developer.apple.com/videos/play/wwdc2026/241/).
- 문맥 크기 충돌: WWDC26 그룹 랩에서는 온디바이스 문맥이 "이전과 같은 4,096, 입출력 공용"이라고 했다는 요약이 있다 — [WWDC26 Group Lab](https://developer.apple.com/videos/play/wwdc2026/8121/). 반면 세션 예제와 **[로컬 실측]**은 `contextSize = 8192`. 기기·OS에 따라 다를 수 있으니 코드에서 `contextSize`를 읽어야 한다.
- TN3193(WWDC25 무렵 작성): 중·일·한 같은 다바이트 언어는 대략 글자 하나가 토큰 하나 — [TN3193](https://developer.apple.com/documentation/technotes/tn3193-managing-the-on-device-foundation-model-s-context-window). **[로컬 실측]**은 한국어 약 1.7자/토큰(새 15만 어휘 토크나이저 영향으로 추정).
- [로컬 실측, M2 8 GB, macOS 27.3]
  - `availability = available`, `supportsLocale(ko_KR) = true`, `supportedLanguages` 24개 로캘(`ko` 포함)
  - 106자 문단 = 62토큰, 5,030자 회차형 텍스트 = 2,927토큰(1.72~1.76자/토큰)
  - 짧은 문단 한 줄 요약 1.1~2.3초, `@Generable`(인물 배열·장소 배열) 추출 1.55초 → 인물 `["민준","서연","카이렌"]`, 장소 `["서울역","검은 탑"]`(조사 없이 정확). `permissiveContentTransformations` 가드레일 변형은 6.2초에 `노인`까지 인물로 넣음
  - 5,030자 회차 → "지난 이야기 3문장"(최대 출력 200토큰) 4.57초 / 3.96초
  - 약 15,000자 입력 → 오류 `Content contains 8836 tokens, which exceeds the maximum allowed context size of 8192.`
  - 호출하는 앱 프로세스 최대 RSS 약 16 MB, 추론은 `TGOnDeviceInferenceProviderService` 확장에서 실행
  - 기본 가드레일이 평범한 소설 문단(`…얼굴이 하얗게 질렸다` 포함)에 `May contain unsafe content`를 던진 적이 1번 있음(재현 여부 미확인). 폭력·범죄가 흔한 장르 웹소설에서는 가드레일 거부를 정상 경로로 처리해야 함
- Writing Tools: TextKit 2를 써야 전체(인라인) 경험, TextKit 1은 다시 쓴 결과를 패널로만 보여 주는 제한 경험. `writingToolsBehavior`를 `.limited`(패널) 또는 `.none`(끄기)으로 정할 수 있음 — [WWDC24 "Get started with Writing Tools"](https://developer.apple.com/videos/play/wwdc2024/10168/), [Apple Docs: NSWritingToolsBehavior](https://developer.apple.com/documentation/appkit/nswritingtoolsbehavior.md). 3자 자료는 TextKit 2 뷰에서 `layoutManager`를 건드리면 TextKit 1로 되돌아가 Writing Tools 인라인 지원을 잃는다고 경고 — [Writing Tools Integration (3자)](https://sitapix.github.io/apple-text/skills/apple-text-writing-tools/).

### Inferences
- **문맥 예산**: 8,192토큰 ≈ 한국어 1만 4천 자(출력 포함). 회차 하나 + 지시문 + 출력은 들어가고, 두 회차가 한계. 작품 전체 질의는 (1) 3장 언급 색인으로 해당 인물·용어가 나온 회차 고르기 → (2) 회차별 요약(약 300자) 캐시 → (3) 10화 단위 묶음 요약 같은 계층(map-reduce) 방식이어야 한다. 회차 요약 생성은 약 4~5초 × 회차 수(300화면 약 20~25분)라 백그라운드·사용자 요청 시에만, 결과는 프로젝트 안 일반 파일로 저장(평문 저장 원칙 유지).
- **쓸 만한 용도 순위**: ① 설정집 후보 뽑기(구조화 출력이 정확하고 빠름, 사용자가 "추가" 눌러 확정) ② "지난 이야기"/회차 요약 초안 ③ 선택한 인물의 이전 묘사 모아 보기(색인으로 문단 고르고 모델은 요약만) ④ 선택 문단 교정 제안. 연속성(설정 모순) 자동 판정은 3B 모델·짧은 문맥으로 신뢰하기 어렵다 — "이 문단과 설정집 카드가 어긋나 보이는 곳" 같은 좁은 질문으로만.
- **아키텍처**: FoundationModels는 Foundation이 아니므로 NovelCore에 넣지 말고 앱 쪽에 두되 NovelCore에는 "요약기/추출기" 프로토콜만 둔다(iOS도 같은 프레임워크가 있음). `availability`·`supportsLocale`이 false인 기기(Apple Intelligence 꺼짐, Siri 언어가 비지원 언어)에서 기능을 숨긴다.
- **Writing Tools**: 편집기가 TextKit 1(확정 결정)이라 패널형만. 추가 비용 0으로 "다시 쓰기·교정"을 얻으니 기본값 유지가 이득. 다만 한글 조합 중 동작은 실제 앱에서 확인해야 한다.
- Private Cloud Compute(32K)는 "완전 오프라인" 원칙과 맞지 않으므로 넣는다면 명시적 선택 기능으로만.

### Gaps
- 8 GB Mac에서 모델이 메모리를 얼마나 차지하는지(가중치 매핑 포함) 정확한 값은 못 잼(시스템 프로세스 RSS 일부만 보임).
- 긴 생성(수백 토큰) 속도, 동시에 빌드·테스트가 돌 때의 지연은 재지 않았다.
- Mac Apple Intelligence 하드웨어 조건(M1 이상으로 알려짐)은 이번에 공식 페이지로 확인하지 못했다.
- 온디바이스 모델의 한국어 요약 품질을 체계적으로 평가한 자료는 없다(이번 실측은 2~3건).

## 8. 원고 안전 알고리즘: 원자적 저장, 저널, 충돌 복구, CRDT vs iCloud Drive

### Takeaway
단일 작가 + 평문 파일 구조에는 CRDT(Automerge·Yjs·Peritext)가 과하고 외부 라이브러리 조건에도 걸린다. "임시 파일에 쓰고 원자적 교체 + 필요 시 F_FULLFSYNC + 저장 순서 보장 + 비상 백업"이 기본이고, 앞으로 iOS 동기화는 iCloud Drive 파일 단위 충돌을 `NSFileVersion`으로 감지해 이미 있는 2단 비교 화면으로 사용자에게 고르게 하는 것이 맞다. 진 쪽 버전은 지우지 말고 스냅샷으로 남긴다.

### Cited Findings
- `.atomic` 쓰기는 임시 파일에 쓴 뒤 이름을 바꿔 교체(중간에 죽어도 반쯤 쓴 파일이 남지 않음) — [정전] [Apple Docs: NSData.WritingOptions.atomic](https://developer.apple.com/documentation/foundation/nsdata/writingoptions/atomic).
- macOS의 `fsync`는 드라이브 쓰기 캐시까지 비우지 않을 수 있고, 이를 위해 `F_FULLFSYNC`를 쓴다 — [정전] [fsync(2) man page](https://developer.apple.com/library/archive/documentation/System/Conceptual/ManPages_iPhoneOS/man2/fsync.2.html).
- Peritext(Litt·Lim·Kleppmann·van Hardenberg, CSCW 2022): 서식 구간을 평문 글자열 옆에 두고 구간의 처음·끝 글자의 고유 ID에 묶는다. 서식 결과가 연산 도착 순서와 무관하게 같게 수렴 — [Ink & Switch: Peritext](https://www.inkandswitch.com/peritext/), [Kleppmann 블로그](https://martin.kleppmann.com/2022/11/08/peritext-rich-text-crdt.html).
- Automerge 2.2 리치 텍스트: 트리 대신 "구간(mark)과 블록이 붙은 평문"으로 표현 — [Automerge blog: Rich Text](https://automerge.org/blog/rich-text/).
- iCloud Drive: data scope 충돌은 자동으로 이긴 버전을 고르고 다른 변경은 진 버전으로 남긴다. document scope에서 새 파일 이름이 겹치면 bounced 파일을 만든다 — [TN2336](https://developer.apple.com/library/content/technotes/tn2336/_index.html).
- `NSFileVersion.unresolvedConflictVersionsOfItem(at:)`으로 충돌 버전을 얻고, 해결 뒤 `isResolved = true` 및 쓸모없는 버전 제거. 현재 버전은 iCloud가 "어떤 기준으로" 고른 승자 — [Apple Docs: NSFileVersion](https://developer.apple.com/documentation/foundation/nsfileversion.md), [isResolved](https://developer.apple.com/documentation/foundation/nsfileversion/isresolved.md).
- 동기화 중에는 기기마다 보이는 버전 목록이 다를 수 있다 — [Apple Developer Forums 804253](https://developer.apple.com/forums/thread/804253). "ubiquitous 저장소에 저장했더니 충돌 없이 iCloud 버전을 덮어씀"이라는 제목의 포럼 글도 있다(내용 미확인) — [Forums 808133](https://developer.apple.com/forums/thread/808133).
- 사용자가 고르지 않은 버전은 iCloud Drive가 켜진 모든 기기에서 지워진다 — [Mac 사용 설명서](https://support.apple.com/en-am/guide/mac-help/mh40780).

### Inferences
- CRDT를 Swift로 직접 짜는 건 가능하지만(RGA/Fugue 류) 글자마다 ID를 붙이면 500만 자에 글자당 16~32바이트 → 80~160 MB 추가라 8 GB 조건에서 이득이 없다. 한 사람이 Mac·iPhone을 번갈아 쓰는 경우는 파일 단위 충돌 감지 + "마지막으로 동기화한 스냅샷"을 공통 조상으로 한 문단 단위 3방향 병합(diff3)이면 대부분 자동으로 풀리고, 겹치는 문단만 사용자에게 묻는다.
- iCloud가 진 버전을 다른 기기에서 지울 수 있으므로, 충돌을 감지하면 진 버전 내용을 즉시 지음 스냅샷으로 복사해 둔다("본문을 절대 잃지 않는다" 원칙).
- 키 입력 단위 손실 방지는 회차별 추가 전용 저널(append-only, 주기적 fsync)도 방법이지만, 이미 비상 백업 복원이 있으면 저널은 복잡도 대비 이득이 작다. 저장 경로에 `F_FULLFSYNC`를 넣을지는 성능 측정 후 결정할 일(전원 차단 대비).

### Gaps
- iCloud Drive가 평문 `.md` 파일 충돌을 실제로 어떻게 남기는지(data vs document scope 구분이 일반 앱 폴더에 어떻게 적용되는지) 최신 1차 자료로 확인하지 못했다.
- `.atomic` 쓰기가 내부적으로 `F_FULLFSYNC`까지 하는지는 문서에서 확인하지 못했다.

## Implications for 지음

### Takeaway
값 대비 비용이 가장 좋은 것은 "설정집 언급 엔진 하나(Aho–Corasick + 한국어 조사 규칙 + 자모 비교)"를 만들고 그 위에 밑줄·회차별 등장 수·이름 오타·동시 등장·미등장 알림·맞춤법 사전·LLM 검색 범위 고르기를 모두 얹는 것이다. 모든 계산이 회차당 1 ms 안팎이라 키 입력 경로와 한글 조합을 건드리지 않고 "멈춘 뒤 백그라운드"로 충분하다. 온디바이스 LLM은 선택 기능(요약·후보 추출)으로, 감정 곡선·자동 화자 판별·CRDT·형태소 분석기 내장은 하지 않는다.

### Cited Findings
- 근거 수치는 위 각 장의 [로컬 실측]과 출처를 따른다: AC 회차당 0.117 ms·500만 자 117 ms(3장), NaturalLanguage 한국어 품사·개체명 불가(2장), FM 8,192토큰·1.7자/토큰·회차 요약 4~5초·추출 1.5초(7장), NSSpellChecker 한국어 부분 지원(4장), BookNLP 화자 판별 0.42~0.78(6장), Writing Tools TextKit 1 = 패널형(7장).

### Inferences
기능별 제안(비용은 Swift 초보 1인 기준 대략치, 성능은 실측에서 추정):

| # | 기능 | 알고리즘·위치 | 예상 성능 | 대략 비용 |
|---|---|---|---|---|
| 1 | 설정집 이름 자동 인식·밑줄·회차별 등장 수(계획된 기능) | NovelCore: UTF-16 Aho–Corasick(가장 왼쪽·가장 긴 일치) + 왼쪽 경계 + 오른쪽 허용 뒤붙이(조사·애칭 `이`·호칭) + 이름별 제외 목록. 앱: 조합 끝난 뒤 300~500 ms 대기 → 백그라운드로 현재 회차 재검사 → `NSLayoutManager` 임시 속성으로 밑줄 통째 교체. 작품 전체는 회차 파일 수정 시각 캐시로 바뀐 회차만 | 회차 0.1 ms + 그리기, 작품 500만 자 첫 색인 0.1~0.2초 + 파일 읽기 | 1.5~2주 |
| 2 | 이름 오타·표기 흔들림 경고(민쥰/민준, 서현/서연) | NFD 자모 Levenshtein ≤1, 길이·첫 초성으로 먼저 거름, 조사 뗀 어간만 비교 | 회차 수 ms | 2~3일 |
| 3 | 초성 검색(설정집·회차 목록) | 음절 산술 `(code−0xAC00)/588` | 즉시 | 0.5~1일 |
| 4 | 퇴고 보기: 같은 어미 연속, 가까운 반복, 1,000자당 과다 단어, 긴 문장, 쉼표·말줄임표 밀도, 대사 비율 | 자체 문장 분리기(따옴표·말줄임표 인식) + O(n) 해시맵. 퇴고 보기를 켰을 때만 표시 | 회차 5 ms 미만 | 1~1.5주 |
| 5 | 번역투·피동·자주 틀리는 말 표시 | #1 엔진 재사용(닫힌 목록 정확 일치) + 소수 정규식, 항목별 끄기·이유 한 줄 | 회차 1 ms 안팎 | 3~5일(+목록 다듬기 계속) |
| 6 | 인물 등장 표·동시 등장 표·"N화째 미등장"·복선 태그 목록 | #1 결과 집계(행렬 n²), 복선은 사용자 태그 | 즉시 | 3~5일 |
| 7 | 스냅샷 비교 개선 | 문단 단위 → 바뀐 문단 쌍 글자 단위 Myers(표준 라이브러리 `difference(from:)`) + 짧은 같은 조각 합치기, 시간 한도 넘으면 문단 단위만 | 보통 ms, 통째 재작성도 백그라운드 100 ms 안팎 예상 | 2~4일 |
| 8 | 스냅샷 저장 효율 | 회차별 전체 사본 + 내용 해시 중복 제거(+오래된 것 LZFSE 압축) | 회차 15 KB | 2~3일 |
| 9 | 맞춤법 밑줄 켜기 옵션 | NSTextView 내장 연속 맞춤법(한국어 부분 지원) | 시스템 처리 | 0.5일 + 조합 중 실제 앱 확인 |
| 10 | AI 보조(선택, 기기 지원 시만): 설정집 후보 뽑기, 회차 요약·"지난 이야기", 인물 이전 묘사 모아 보기 | FoundationModels(앱 쪽, NovelCore엔 프로토콜만), `@Generable` 구조화 출력, 검색 범위는 #1 색인으로 고름, 요약은 프로젝트 안 파일로 캐시, `contextSize`/`tokenCount`로 잘라 넣기, 가드레일 거부·문맥 초과 오류를 정상 경로로 처리 | 추출 약 1.5초/문단, 요약 약 4~5초/회차, 앱 메모리 약 16 MB | 1.5~2주 |
| 11 | Writing Tools | 기본값 유지(TextKit 1 → 패널형), 조합 중 동작 확인만 | 시스템 처리 | 0.5일 |
| 12 | (iOS 동기화 때) 충돌 처리 | `NSFileVersion` 충돌 감지 → 진 버전 즉시 스냅샷 보관 → 마지막 동기화 스냅샷 기준 문단 3방향 병합 → 겹친 곳만 2단 비교 화면 | 파일 단위 | 1~2주(iOS 단계) |

하지 말 것(근거): 한국어 감정 곡선 그래프(한국어 감성 수단 없음, 회차가 분석 창보다 훨씬 작음), 자동 대사 화자 판별(영어 최고도 0.78), 자동 복선·시간선 모순 탐지(3B 모델·1만 4천 자 문맥), CRDT 도입(외부 라이브러리 또는 글자당 ID 메모리), Kiwi/MeCab 내장(외부 라이브러리, 278 MB 메모리), 부산대 온라인 API(오프라인 원칙·계약 필요), `NLContextualEmbedding` 의미 검색(품질 미확인 대비 비용 큼).

공통 원칙: 분석은 전부 키 입력 경로 밖(대기 후 백그라운드, 회차 본문은 대기 시점에 한 번만 복사), `hasMarkedText` 동안 밑줄·표시 갱신 금지, 결과는 "오류"가 아니라 "살펴볼 곳"으로 표시하고 항목마다 끌 수 있게. PLAN 원칙대로 각 기능에 "30일 동안 내 연재에 실제로 쓰면 남김" 같은 유지 조건을 붙인다.

### Gaps
- 위 비용은 추정이다. 특히 #1의 밑줄 그리기와 조합 중 동작은 `verify-noveleditor`로 실제 앱에서 확인해야 한다.
- 실제 원고(더미가 아닌)에서 #1·#2·#5의 오탐률은 재지 않았다. 더미 프로젝트로 먼저 잰 뒤 허용 뒤붙이·제외 목록을 조정해야 한다.
- #10의 한국어 요약 품질과 가드레일 거부 빈도는 2~3건만 봤다. 장르(무협·스릴러) 원고로 더 시험해야 한다.
