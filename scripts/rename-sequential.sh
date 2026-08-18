#!/bin/bash
set -euo pipefail

usage() {
  echo "사용법: rename-sequential.sh <사진폴더> [작업폴더]"
  echo "  촬영 시각 순으로 001, 002 ... 로 이름을 바꾼다."
  echo "  같은 이름의 RAW/JPG 짝은 같은 번호를 받는다."
  exit 1
}

DIR="${1:-}"
[ -n "$DIR" ] && [ -d "$DIR" ] || usage
DIR="$(cd "$DIR" && pwd)"
WORK="${2:-$DIR/.photo-sort}"
mkdir -p "$WORK"

MAP="$WORK/rename-map.txt"
UNDO="$WORK/undo-rename.sh"
ORDER="$WORK/order.txt"

command -v exiftool >/dev/null || { echo "중단: exiftool 이 필요합니다 (brew install exiftool)"; exit 1; }

cd "$DIR"

EXTS='jpg|jpeg|dng|arw|cr2|cr3|nef|raf|orf|rw2|heic|png|tif|tiff'

bases=()
while IFS= read -r b; do
  [ -n "$b" ] && bases+=("$b")
done < <(ls -1 | grep -iE "\.($EXTS)$" | sed 's/\.[^.]*$//' | sort -u)

TOTAL=${#bases[@]}
[ "$TOTAL" -gt 0 ] || { echo "중단: 대상 이미지가 없습니다"; exit 1; }

WIDTH=3
[ "$TOTAL" -ge 1000 ] && WIDTH=4

echo "대상 ${TOTAL}장"

: > "$ORDER"
for b in "${bases[@]}"; do
  rep=""
  for f in "$b".*; do
    case "$f" in
      *.[jJ][pP][gG] | *.[jJ][pP][eE][gG]) rep="$f"; break ;;
    esac
  done
  [ -n "$rep" ] || rep=$(ls -1 "$b".* | head -1)
  t=$(exiftool -q -q -d "%s" -p '$DateTimeOriginal' "$rep" 2>/dev/null || true)
  [ -n "$t" ] || t=$(stat -f %m "$rep")
  printf '%s\t%s\n' "$t" "$b" >> "$ORDER"
done

byname=$(printf '%s\n' "${bases[@]}")
bytime=$(sort -n -k1,1 "$ORDER" | cut -f2)

if [ "$byname" != "$bytime" ]; then
  echo
  echo "경고: 파일명 순서와 촬영 시각 순서가 다릅니다."
  echo "촬영 시각 순으로 진행합니다. 카메라 두 대의 시계가 어긋났을 수 있으니 결과를 확인하십시오."
  echo
fi

sorted=()
while IFS= read -r b; do sorted+=("$b"); done <<< "$bytime"

STAMP="__pst$$"
: > "$MAP"
{
  echo "#!/bin/bash"
  echo "set -euo pipefail"
  echo "cd \"$DIR\""
} > "$UNDO"

for ((i = 0; i < TOTAL; i++)); do
  b="${sorted[$i]}"
  n=$(printf "%0${WIDTH}d" $((i + 1)))
  for f in "$b".*; do
    [ -f "$f" ] || continue
    ext="${f##*.}"
    mv "$f" "$STAMP-$n.$ext"
  done
done

for ((i = 0; i < TOTAL; i++)); do
  b="${sorted[$i]}"
  n=$(printf "%0${WIDTH}d" $((i + 1)))
  for f in "$STAMP-$n".*; do
    [ -f "$f" ] || continue
    ext="${f##*.}"
    mv "$f" "$n.$ext"
    printf '%s.%s -> %s.%s\n' "$b" "$ext" "$n" "$ext" >> "$MAP"
    printf 'mv "%s.%s" "%s.%s"\n' "$n" "$ext" "$b" "$ext" >> "$UNDO"
  done
done

chmod +x "$UNDO"

echo "완료: ${TOTAL}장을 001~$(printf "%0${WIDTH}d" "$TOTAL") 로 변경"
echo "대응표: $MAP"
echo "되돌리기: bash \"$UNDO\""
