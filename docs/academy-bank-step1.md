# 학원용 문제 은행 1단계 설계: 학원 단위 + 학원 로컬 문제 은행

지금 QLEAR는 선생님 한 명이 단위이고, 문제 은행은 기기 안 IndexedDB(`qlbank`)에만 저장된다.
1단계는 "학원"을 새 단위로 만든다. 서버(Firestore)에는 접속·구성원·브랜드·유형 체계 같은 작은 정보만 두고,
문제와 이미지는 **학원 로컬**에 둔다 (2026-12-07 결정: 기기 저장 기본 + 원하는 학원은 공유 폴더 연결).

## 원칙: 학원 DB에 접속해야 문제 은행이 시작된다

문제 은행 화면은 학원 DB 접속이 끝난 뒤에만 열린다. 접속 전에는 접속 화면 하나만 보인다.

1. 로그인 (지금 쓰는 Google 로그인 그대로)
2. 학원 코드 입력 → `academyCodes/{code}`로 학원을 찾는다
3. 내가 그 학원의 구성원인지 확인 (`academies/{aid}/members/{uid}`). 처음이면 강사로 가입
4. 학원 정보(이름, 로고, 색)를 받아 화면에 적용
5. 이 학원의 로컬 저장소를 연다 (`QLEAR_LOCAL.open`): 기기 저장 또는 지난번에 연결한 공유 폴더
6. 그때부터 문제 은행 시작. 접속 정보는 기기에 기억해 다음부터는 자동 접속

접속이 끊기거나 구성원에서 빠지면 문제 은행은 다시 접속 화면으로 돌아간다.
기존 1인 선생님 모드(`teachers/`, `codes/`)는 그대로 두고 건드리지 않는다.

## 데이터 구조 (Firestore)

| 경로 | 내용 | 누가 쓰나 |
| --- | --- | --- |
| `academies/{aid}` | `name`, `ownerUid`, `brand{color, logo}`, `createdAt` | 원장 |
| `academies/{aid}/members/{uid}` | `role`(`owner`/`teacher`), `email`, `code`(가입에 쓴 코드), `at` | 원장이 만들고, 강사는 코드로 자기 것만 만든다 |
| `academyCodes/{code}` | `aid` | 원장 |
| `academies/{aid}/taxonomy/academy` | 우리 학원 유형 체계(원장): `json`(QLEAR_ENGINE profile), `by`, `at` | 원장 |
| `academies/{aid}/taxonomy/{uid}` | 선생님 내 조정: 같은 모양 | 본인 |

`brand`는 `{color, logo}`. 로고는 200KB 이하 data URL로 학원 문서에 바로 넣는다 (Storage 안 씀).

학생 쪽 컬렉션(`students/`, `asg/` 등)은 이번 단계에서 바꾸지 않는다.

## 문제·이미지: 학원 로컬 (`lib/academy-local.js`)

결정(2026-12-07): 서버에 문제를 다 올리지 않는다. 앞서 정한 "이미지까지 서버" 결정을 바꾼다.

| 저장 방식 | 어디에 | 누가 함께 쓰나 | 조건 |
| --- | --- | --- | --- |
| 기기 저장 (기본) | 이 브라우저 IndexedDB `qlear.ab.<aid>` (`items`, `images`) | 나만. 나눌 땐 공유 폴더로 옮겨 담기 | 모든 브라우저 |
| 공유 폴더 (선택) | 원장 PC·NAS·동기화 폴더 안 `qlear-bank/` | 같은 폴더를 연결한 같은 학원 선생님 | PC의 크롬·엣지 (File System Access API) |

공유 폴더 모양:

```
qlear-bank/academy.json        {aid, name}  다른 학원 폴더면 연결을 막는다
qlear-bank/items/<iid>.json    문항 하나 = 파일 하나 → 동시에 넣어도 서로 덮어쓰지 않음
qlear-bank/images/<iid>.webp   문항 이미지
```

문항 모양: `id`, `aid`, `bookId`, `page`, `no`, `subject`, `unit`, `typeCode`(엔진 유형), `engineTop`, `schemeCode`(우리 학원 유형), `reviewed`, `diff`, `answer`, `text`, `src`(`book`/`own`/`exam`), `curriculum`(`2022`/`2015`), `createdBy`, `at`.

- 폴더 권한은 브라우저가 기억하지만, 다시 열면 한 번 더 눌러 허락해야 할 수 있다 (`mode()`가 `folder-locked` → `unlock()`).
- 기기에 모아 둔 문항은 `copyDeviceToFolder()`로 공유 폴더에 옮겨 담는다 (이미 있는 건 건너뜀).
- 백업은 학원 몫이다. 공유 폴더를 NAS·구글 드라이브 데스크톱 폴더에 두면 그쪽 백업을 그대로 쓴다.
- 문제 원본이 학원 밖으로 나가지 않아 저작권·서버 비용 부담이 줄어든다. 다만 학원 밖(집)에서는 공유 폴더가 동기화 폴더가 아니면 보이지 않는다.

## 이 PR에 들어 있는 것

- `firestore.rules`: 기존 규칙은 그대로 두고 `academies`(+`members`, `taxonomy`), `academyCodes` 규칙만 추가. 문항 컬렉션은 없음
- `lib/academy-db.js`: 학원 DB 접속, 브랜드 저장, 유형 체계 읽기·쓰기, `profile()`(학원 기본 + 내 조정 → 분류 엔진 옵션)
- `lib/academy-local.js`: 학원 로컬 문제 은행 (기기 저장 + 공유 폴더)

## 다음 PR (이번에는 하지 않음)

- `lite.html` 문제 은행 모듈에 접속 화면 연결, `QLEAR_ACADEMY.connected()`가 아니면 은행을 열지 않기
- 기존 기기 안 `qlbank` 문항을 학원 로컬 은행으로 옮겨 담기
- 위 변경 후 CLAUDE.md 규칙대로 `tools/build-cbeta.js`로 cbeta.html, bank.html 다시 만들기
- 원장 화면: 학원 만들기, 학원 코드 발급, 로고·색 설정, 공유 폴더 연결 안내

## 적용 방법

1. Firebase 콘솔 → Firestore → 규칙에 `firestore.rules` 전체를 붙여 넣고 게시
Storage는 쓰지 않는다 (켤 필요 없음).
