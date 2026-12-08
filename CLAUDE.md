# rainsafter (QLEAR) 작업 규칙

- 클로즈드 베타 링크는 하나로 고정: https://wontaekim731.github.io/rainsafter/cbeta.html (이름 바꾸지 않음)
- cbeta.html은 lite.html을 줄여 만든 파일. **lite.html을 고쳐 올릴 때마다 같이 다시 만들어 함께 커밋**:
  `npm i terser csso` (아무 폴더) 후 `NODE_PATH=<그 폴더>/node_modules node tools/build-cbeta.js` → cbeta.html, bank.html, lib/cb-*-<해시>.js
- 소개 페이지는 introA.html(선생님용 최신) · introB.html(맨 처음 소개 = intro-v1 내용: "과제 내주면, 제대로 해 오는 건 한 명" + A·B·C 문제지) 두 개. intro-teacher.html은 introA로 넘기는 껍데기라 고치지 않음. intro.html은 5장면(학생 중심) 소개로 따로 남겨 둠
- introP.html: 제휴·파트너용 소개 (introB에서 무료 베타·앱 링크를 모두 뺀 것, noindex). introB를 크게 고치면 같이 맞춤
- lite.html 버전을 올릴 때 verTag 옆 `<span id="verNote" hidden>`에 바뀐 점 한 줄을 같이 고침 (선생님 화면 새 버전 띠에 그대로 보임)
- 문제 은행: https://wontaekim731.github.io/rainsafter/bank.html (lite.html 안 '문제 은행' 모듈, 빌드가 cbeta와 함께 bank.html도 만듦 · 로컬 확인은 lite.html?bank). 저장은 기기 안 IndexedDB 'qlbank'
- ppt.html: 수업 PPT 가리개 (pptx를 넣으면 슬라이드마다 문제 첫 줄 아래 가림 상자 + 누르면/→키로 사라지는 애니메이션, 브라우저 안에서만 처리, lib/jszip-3.10.1.min.js 사용, noindex)
- lib/qlear-engine.js: 문제 분류 엔진 공유본 (사진 → 유형 순위, `QLEAR_ENGINE.classify(그림,{subject})`). 다른 페이지·프로젝트는 `<script src="https://wontaekim731.github.io/rainsafter/lib/qlear-engine.js">` 한 줄로 씀. fillin.html의 ENG(vec·rules·engine-v5)를 고치면 이 파일도 같이 맞춤
- taxonomy.html: 우리 학원 유형 체계 손보기 (선다형 단계 화면 · 유형 나누기는 예시 문제에 "그대로/바꾸기"로 답하면 엔진의 learnSplit·splitDecide가 기준을 만듦 · 학원 로컬 은행에 문제가 없으면 예시 문제로 동작 · 저장은 기기 localStorage, 학원 DB 접속 시 서버 유형 체계에도, noindex)
- start.html: 문제 은행 시험판 (화면 3개로 단순화: 접속 한 화면 → 기준 문제집 하나 고르기(차례 = 우리 학원 유형 트리: 과목 > 대단원 > 큰 유형 > 엔진 세부 유형) → 홈(큰 버튼 2개 + 최근 시험지, 왼쪽 위 [Q 홈]으로 어디서든 돌아옴) → 탭 2개 '문제 찾기'(트리 + 문제, 담기 하나, ⋯에 쌍둥이·유형 바꾸기) · 모으기 맨 앞 '파일 정리'(실제 폴더 고르기: showDirectoryPicker 핸들을 IndexedDB 'qlear.dir'에 기억, 안 되면 webkitdirectory · 파일·폴더 이름으로 책·문제/해설/문제+해설 짐작 → 고르면 바로 읽기 시작(lib/pdf.min.js, 진행률 파일·쪽 단위, 쪽수·스캔 여부·해설 시작 쪽·객관식 수, 해설 쪽 찾으면 문제+해설로), 애매한 줄만 선생님이 고름, 문제↔해설 짝 P.pairs, 파일 이름 바꾸기는 선택) · 모으기에서 '유형 라벨'(책 차례 단원·시작 쪽 확인 → 책 전체 라벨, 엔진 classifyText와 다른 문제만 묻기, P.bookLabels) · '시험지 만들기'(트리 체크 범위 + 문항 수 + 난이도 3개만, 나머지는 세부 설정, 문항 수는 시험지 전체 기준). 유형 옮기기·손보기·기준 문제집 바꾸기는 '고급' 메뉴. 예시 데이터, 저장은 localStorage 'qlear.tree.me', 학원 DB 접속 시 서버에도, noindex). 진짜 문제 은행: 같은 주소(github.io·localhost)면 정리 끝 뒤 '문제 모으기' 아래에 bank.html?in=start(로컬은 lite.html?bank&in=start)를 app 밖 #bankDock iframe으로 띄우고 postMessage로 정리 결과·폴더 핸들을 넘김(qlbank-start/qlbank-status). 문항은 IndexedDB 'qlbank' items를 같은 모양으로 열어 REAL로 읽고, 있으면 찾기·시험지에 예시 대신 잘라 낸 그림으로 나옴. claude 링크(틀 안)는 bank.html 링크 카드. taxonomy.html은 고급 화면. 새 기능은 메인 화면에 바로 올리지 말고 세부 설정·고급에 먼저 둠
