# 학원용 문제 은행 1단계 설계: 학원 단위 + 공유 문제 은행

지금 QLEAR는 선생님 한 명이 단위이고, 문제 은행은 기기 안 IndexedDB(`qlbank`)에만 저장된다.
1단계는 "학원"을 새 단위로 만들고, 문제 은행을 학원 서버(Firestore + Storage)에 두어 강사 여러 명이 함께 쓰게 한다.

## 원칙: 학원 DB에 접속해야 문제 은행이 시작된다

문제 은행 화면은 학원 DB 접속이 끝난 뒤에만 열린다. 접속 전에는 접속 화면 하나만 보인다.

1. 로그인 (지금 쓰는 Google 로그인 그대로)
2. 학원 코드 입력 → `academyCodes/{code}`로 학원을 찾는다
3. 내가 그 학원의 구성원인지 확인 (`academies/{aid}/members/{uid}`). 처음이면 강사로 가입
4. 학원 정보(이름, 로고, 색)를 받아 화면에 적용
5. 그때부터 문제 은행 시작. 접속 정보는 기기에 기억해 다음부터는 자동 접속

접속이 끊기거나 구성원에서 빠지면 문제 은행은 다시 접속 화면으로 돌아간다.
기존 1인 선생님 모드(`teachers/`, `codes/`)는 그대로 두고 건드리지 않는다.

## 데이터 구조 (Firestore)

| 경로 | 내용 | 누가 쓰나 |
| --- | --- | --- |
| `academies/{aid}` | `name`, `ownerUid`, `brand{color, logoPath, iconPath}`, `createdAt` | 원장 |
| `academies/{aid}/members/{uid}` | `role`(`owner`/`teacher`), `email`, `code`(가입에 쓴 코드), `at` | 원장이 만들고, 강사는 코드로 자기 것만 만든다 |
| `academyCodes/{code}` | `aid` | 원장 |
| `academies/{aid}/books/{bid}` | 문제집 정보: `title`, `publisher`, `curriculum`(`2022`/`2015`), `subject`, `pages` | 구성원 |
| `academies/{aid}/items/{iid}` | 문항: `bookId`, `page`, `no`, `subject`, `unit`, `typeCode`(엔진 유형 코드), `typeName`, `typeP`(엔진 확률), `reviewed`(강사 검수 여부), `diff`, `answer`, `text`, `imgPath`, `src`(`book`/`own`/`exam`), `curriculum`, `createdBy`, `at` | 구성원 |

학생 쪽 컬렉션(`students/`, `asg/` 등)은 이번 단계에서 바꾸지 않는다.

## 이미지 (Storage)

결정: 문제 이미지까지 학원 서버에 둔다 (2026-12-07).

- 문항 이미지: `academies/{aid}/items/{iid}.webp`
- 학원 로고: `academies/{aid}/brand/logo.png`, `academies/{aid}/brand/icon.png`
- 구성원만 읽고 쓴다. 파일 크기는 문항 2MB, 로고 1MB 이하.

시중 문제집 스캔이 서버에 올라가므로, 이용 약관에 "학원 내부 수업용으로만 사용" 조항과 업로드 책임을 명시해야 한다.
새 Storage 버킷은 Firebase 종량제(Blaze) 요금제가 필요할 수 있다.

## 이 PR에 들어 있는 것

- `firestore.rules`: 기존 규칙은 그대로 두고 `academies`, `academyCodes` 규칙만 추가
- `storage.rules`: 새 파일. Firestore의 구성원 문서를 보고 권한을 정한다
- `lib/academy-db.js`: 학원 DB 접속 모듈. 문제 은행이 이 모듈의 `connect()`가 끝난 뒤에만 시작되도록 쓰는 용도

## 다음 PR (이번에는 하지 않음)

- `lite.html` 문제 은행 모듈에 접속 화면 연결, `QLEAR_ACADEMY.connected()`가 아니면 은행을 열지 않기
- 기기 안 `qlbank` 문항을 학원 은행으로 올리는 "내 기기 문제 올리기"
- 위 변경 후 CLAUDE.md 규칙대로 `tools/build-cbeta.js`로 cbeta.html, bank.html 다시 만들기
- 원장 화면: 학원 만들기, 학원 코드 발급, 로고·색 설정

## 적용 방법

1. Firebase 콘솔 → Firestore → 규칙에 `firestore.rules` 전체를 붙여 넣고 게시
2. Firebase 콘솔 → Storage를 켜고 → 규칙에 `storage.rules`를 붙여 넣고 게시
