#!/bin/bash
set -euo pipefail

usage() {
  echo "사용법: make-thumbs.sh <사진폴더> <출력폴더> [긴변픽셀=900] [시트당장수=36]"
  echo "  EXIF 회전을 픽셀에 반영한 축소본과 번호가 붙은 컨택트시트를 만든다."
  exit 1
}

DIR="${1:-}"
OUT="${2:-}"
[ -n "$DIR" ] && [ -d "$DIR" ] && [ -n "$OUT" ] || usage
DIR="$(cd "$DIR" && pwd)"
SIZE="${3:-900}"
PER="${4:-36}"

command -v magick >/dev/null || { echo "중단: ImageMagick 이 필요합니다 (brew install imagemagick)"; exit 1; }

mkdir -p "$OUT"
OUT="$(cd "$OUT" && pwd)"
cd "$DIR"

thumbs=()
for f in *.[jJ][pP][gG] *.[jJ][pP][eE][gG]; do
  [ -f "$f" ] || continue
  magick "$f" -auto-orient -resize "${SIZE}x${SIZE}" -strip "$OUT/${f%.*}.jpg"
  thumbs+=("$OUT/${f%.*}.jpg")
done

n=${#thumbs[@]}
[ "$n" -gt 0 ] || { echo "중단: JPG 가 없습니다"; exit 1; }
echo "축소본 ${n}장 생성: $OUT"

sheet=1
start=0
while [ "$start" -lt "$n" ]; do
  chunk=("${thumbs[@]:$start:$PER}")
  magick montage -label '%t' -pointsize 22 -fill white "${chunk[@]}" \
    -tile 6x -geometry 260x260+6+6 -background '#222222' \
    "$OUT/sheet$sheet.jpg"
  echo "컨택트시트: $OUT/sheet$sheet.jpg  (${#chunk[@]}장)"
  sheet=$((sheet + 1))
  start=$((start + PER))
done
