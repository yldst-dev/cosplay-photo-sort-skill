# cosplay-photo-sort

행사에서 찍은 코스프레 사진을 코스어별 폴더로 분류하는 Claude Code 스킬입니다.

행사 촬영은 보통 한 사람당 인물 사진 3~7장을 찍고, 마지막에 그 사람이 자기 X 프로필을
띄운 휴대폰을 들어 보이면 그것을 한 장 찍는 식으로 이어집니다. 그래서 촬영본을 번호순으로
훑으면 `인물 인물 인물 [계정화면]` 이 반복됩니다. 이 스킬은 그 패턴을 읽어 촬영 그룹을
나누고, 계정 화면에서 아이디를 판독해 아이디별 폴더를 만들어 줍니다.

## 하는 일

- 촬영 시각 순서대로 `001`, `002` ... 로 이름 정리 (RAW/JPG 짝 유지)
- 계정 화면과 인물 사진을 가려내 촬영 그룹으로 분리
- **EXIF 촬영 시각 간격으로 그룹 나눔을 자동 검증**
- 아이디별 폴더 생성, 계정 화면은 `_계정` 하위 폴더로
- 각 폴더에 X 프로필 바로가기(`.webloc`) 생성
- 모든 단계마다 되돌리기 스크립트 자동 생성

사진을 보고 누가 누구인지 판단하는 부분은 Claude 가 이미지를 직접 읽어 처리하고,
파일을 옮기고 검증하는 부분은 아래 스크립트가 처리합니다.

## 필요한 것

```
brew install exiftool imagemagick
```

macOS 기준으로 만들었습니다. 마지막 단계에서 만드는 `.webloc` 은 macOS 전용 형식이라
다른 운영체제에서는 그 단계만 동작하지 않습니다. 나머지 단계는 문제없습니다.

## 설치

개인 스킬로 쓰려면 홈 디렉터리 아래에 둡니다.

```
git clone <저장소 주소> ~/.claude/skills/cosplay-photo-sort
```

특정 프로젝트에서만 쓰려면 `<프로젝트>/.claude/skills/` 아래에 두어도 됩니다.
폴더 이름은 `SKILL.md` 의 `name:` 값과 같은 `cosplay-photo-sort` 로 유지하십시오.

## 사용

Claude Code 에서 그냥 말로 시키면 됩니다.

```
이 폴더 사진들 코스어별로 분류해줘
```

또는 슬래시 명령으로 직접 부릅니다.

```
/cosplay-photo-sort
```

## 스크립트를 따로 쓰기

Claude 없이 셸에서 단계별로 실행해도 됩니다. 인자 없이 실행하면 사용법이 나옵니다.

| 스크립트 | 하는 일 |
|---|---|
| `rename-sequential.sh` | 촬영 시각순으로 `001`부터 번호 매기기 |
| `make-thumbs.sh` | 축소본과 번호 라벨이 붙은 컨택트시트 생성 |
| `zoom.sh` | 계정 화면 아이디 판독용 확대 |
| `verify-groups.sh` | 배정, 짝, 촬영 시각 간격 3중 검증 |
| `classify.sh` | 구성표대로 폴더 분류 |
| `make-weblocs.sh` | X 프로필 바로가기 생성 |

```
S=~/.claude/skills/cosplay-photo-sort/scripts
D=~/Pictures/행사사진
W="$D/.photo-sort"

bash "$S/rename-sequential.sh" "$D"
bash "$S/make-thumbs.sh" "$D" "$W/thumbs" 900
# 축소본을 보고 $W/manifest.txt 를 작성한 뒤
bash "$S/verify-groups.sh" "$D" "$W/manifest.txt"
bash "$S/classify.sh" "$D" "$W/manifest.txt" copy
bash "$S/make-weblocs.sh" "$D"
```

## 구성표 형식

한 줄에 그룹 하나씩 적습니다.

```
그룹번호|인물시작|인물끝|아이디:계정번호 아이디:계정번호
```

```
01|1|7|handle_a:8 handle_b:9
02|10|13|handle_c:14
03|15|18|handle_d:19
```

`01|1|7|handle_a:8` 은 1번부터 7번까지가 인물 사진이고 8번이 그 사람의 계정 화면이라는
뜻입니다. 한 그룹에 여러 명이 있으면 아이디를 여러 개 적습니다.

## 시각 간격 검증

이 도구의 핵심입니다. 같은 사람을 이어서 찍은 사진은 몇십 초 간격이고, 다음 사람으로
넘어갈 때는 몇 분이 뜹니다. `verify-groups.sh` 는 이 성질을 이용해 눈으로 나눈 구간이
실제 촬영 흐름과 맞는지 확인합니다.

```
그룹 안 최대 간격  :    62초  (027->028)
그룹 경계 최소 간격:   220초  (047->048)

판정: 경계가 내부보다 3.5배 넓음. 구간 나눔이 촬영 흐름과 일치.
```

경계 간격이 내부 간격보다 좁은 곳이 있으면 그 구간을 잘못 나눈 것이므로 종료코드 1로
멈춥니다. 파일을 옮기기 전에 반드시 이 검증을 통과시키십시오.

## 분류 모드

여러 명이 함께 찍힌 그룹은 사진 한 장에 여러 명이 다 나오므로 나누는 방법이 두 가지입니다.

`copy` 는 아이디마다 폴더를 만들고 사진을 복사합니다. 전달하기 편한 대신 용량이 늡니다.

```
01_handle_a/
  001.DNG  001.JPG  ...
  _계정/
    008.DNG  008.JPG
    @handle_a.webloc
01_handle_b/
  001.DNG  001.JPG  ...        (같은 사진 복사본)
  _계정/
    009.DNG  009.JPG
    @handle_b.webloc
```

`single` 은 그룹마다 폴더 하나를 만들고 이름에 아이디를 `+` 로 잇습니다. 용량이 늘지 않습니다.

```
01_handle_a+handle_b/
  001.DNG  001.JPG  ...
  _계정/
    008.DNG  008.JPG  009.DNG  009.JPG
    @handle_a.webloc  @handle_b.webloc
```

## 되돌리기

모든 스크립트가 작업 폴더(`.photo-sort`)에 되돌리기 스크립트를 남깁니다.

```
bash "$W/undo-classify.sh"   # 폴더 구조를 풀어 평면 상태로
bash "$W/undo-rename.sh"     # 원래 파일명으로
```

분류를 끝낸 뒤 손으로 파일을 지웠다면 되돌리기 스크립트도 함께 고쳐야 합니다.
지운 파일을 원래 자리로 옮기려 들다 실패합니다.

## 주의

아이디를 한 글자라도 잘못 읽으면 사진이 엉뚱한 사람에게 가거나 아무에게도 가지
않습니다. `references/handle-reading.md` 에 판독 요령과 헷갈리는 글자 목록을 정리해
두었습니다. `0`과 `O`, `1`과 `l`, 밑줄 한 개와 두 개가 특히 자주 갈립니다.

문서에 나오는 아이디와 메일 주소는 전부 예시용으로 지어낸 것입니다.

## In English

A Claude Code skill that sorts cosplay event photos into per-cosplayer folders.

At these events a photographer shoots 3-7 frames of one cosplayer, then takes one
more frame of that person holding up their phone showing their X (Twitter) profile.
The skill reads that pattern, splits the roll into shoots, extracts each handle from
the profile screenshot, and files the photos into a folder per handle with a `.webloc`
shortcut to the profile.

The distinguishing piece is verification: the grouping you see by eye is checked
against EXIF capture times. Frames of the same person are seconds apart while the gap
to the next person is minutes, so `verify-groups.sh` fails loudly when a boundary
falls in the wrong place. Nothing is moved until that check passes, and every step
writes its own undo script.

Requires `exiftool` and `imagemagick`. Built for macOS; the `.webloc` step is the only
macOS-specific part. Documentation is in Korean.

## 라이선스

MIT. 자세한 내용은 [LICENSE](LICENSE) 를 보십시오.
