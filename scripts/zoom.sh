#!/bin/bash
set -euo pipefail

usage() {
  echo "사용법: zoom.sh <원본> <출력> [영역] [가로픽셀=1500]"
  echo "  영역에 %가 들어가면 화면 중앙 기준으로 자른다.  예: 78%x62%+0+0"
  echo "  픽셀 좌표를 주면 그 자리를 그대로 자른다.        예: 1100x420+1030+1490"
  echo "  아이디 한 줄만 볼 때는 높이 250 안팎으로 좁게 자를수록 잘 읽힌다."
  exit 1
}

SRC="${1:-}"
OUT="${2:-}"
[ -n "$SRC" ] && [ -f "$SRC" ] && [ -n "$OUT" ] || usage
GEOM="${3:-78%x62%+0+0}"
WIDTH="${4:-1500}"

command -v magick >/dev/null || { echo "중단: ImageMagick 이 필요합니다"; exit 1; }

mkdir -p "$(dirname "$OUT")"

case "$GEOM" in
  *%*) magick "$SRC" -auto-orient -gravity center -crop "$GEOM" +repage \
         -resize "${WIDTH}x" -sharpen 0x1.2 -strip "$OUT" ;;
  *)   magick "$SRC" -auto-orient -crop "$GEOM" +repage \
         -resize "${WIDTH}x" -sharpen 0x1.2 -strip "$OUT" ;;
esac

echo "생성: $OUT"
magick identify -format '원본 %wx%h -> 확대본 ' "$SRC"
magick identify -format '%wx%h\n' "$OUT"
