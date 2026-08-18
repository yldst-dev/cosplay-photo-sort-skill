#!/bin/bash
set -euo pipefail

usage() {
  echo "사용법: classify.sh <사진폴더> <구성표> [모드=copy] [작업폴더]"
  echo
  echo "  copy   아이디마다 폴더를 만들고 여러 명이 나온 사진은 각 폴더에 복사한다."
  echo "  single 그룹마다 폴더 하나를 만들고 이름에 아이디를 + 로 잇는다. 용량이 늘지 않는다."
  echo
  echo "구성표 형식은 verify-groups.sh 와 같다. 실행 전에 반드시 그것부터 통과시키십시오."
  exit 1
}

DIR="${1:-}"
MANIFEST="${2:-}"
[ -n "$DIR" ] && [ -d "$DIR" ] && [ -n "$MANIFEST" ] && [ -f "$MANIFEST" ] || usage
DIR="$(cd "$DIR" && pwd)"
MANIFEST="$(cd "$(dirname "$MANIFEST")" && pwd)/$(basename "$MANIFEST")"
MODE="${3:-copy}"
WORK="${4:-$DIR/.photo-sort}"

case "$MODE" in copy|single) ;; *) echo "중단: 모드는 copy 또는 single"; exit 1 ;; esac

ACCTDIR="_계정"
mkdir -p "$WORK"
PLAN="$WORK/classify-plan.txt"
UNDO="$WORK/undo-classify.sh"

cd "$DIR"

bases=()
while IFS= read -r b; do
  [ -n "$b" ] && bases+=("$b")
done < <(ls -1 2>/dev/null | sed -n 's/^\([0-9][0-9]*\)\.[^.]*$/\1/p' | sort -u)
[ "${#bases[@]}" -gt 0 ] || { echo "중단: 번호로 된 사진이 없습니다"; exit 1; }
WIDTH=${#bases[0]}
pad() { printf "%0${WIDTH}d" "$((10#$1))"; }

exts=()
while IFS= read -r x; do exts+=("$x"); done < <(ls -1 "${bases[0]}".* | sed 's/.*\.//')

echo "=== 사전 검사 ==="
while IFS='|' read -r g s e accts; do
  case "$g" in ''|'#'*) continue ;; esac
  for ((i = 10#$s; i <= 10#$e; i++)); do
    n=$(pad $i)
    for x in "${exts[@]}"; do
      [ -f "$n.$x" ] || { echo "중단: $n.$x 없음"; exit 1; }
    done
  done
  for entry in $accts; do
    n=$(pad "${entry##*:}")
    for x in "${exts[@]}"; do
      [ -f "$n.$x" ] || { echo "중단: 계정 사진 $n.$x 없음"; exit 1; }
    done
  done
  if [ "$MODE" = copy ]; then
    for entry in $accts; do
      d="${g}_${entry%%:*}"
      [ -e "$d" ] && { echo "중단: $d 이미 있음"; exit 1; }
    done
  else
    joined=""
    for entry in $accts; do
      [ -n "$joined" ] && joined="$joined+"
      joined="$joined${entry%%:*}"
    done
    [ -e "${g}_$joined" ] && { echo "중단: ${g}_$joined 이미 있음"; exit 1; }
  fi
done < "$MANIFEST"
echo "  구성표의 모든 사진이 존재하고 만들 폴더가 비어 있음"

if [ "$MODE" = copy ]; then
  extra=0
  while IFS='|' read -r g s e accts; do
    case "$g" in ''|'#'*) continue ;; esac
    c=0
    for entry in $accts; do c=$((c + 1)); done
    [ "$c" -gt 1 ] && extra=$((extra + (10#$e - 10#$s + 1) * (c - 1) + (c - 1)))
  done < "$MANIFEST"
  if [ "$extra" -gt 0 ]; then
    one=$(du -ck $(for x in "${exts[@]}"; do echo "${bases[0]}.$x"; done) | tail -1 | cut -f1)
    need=$((extra * one / 1024))
    avail=$(df -m . | tail -1 | awk '{print $4}')
    echo "  복사로 늘어날 용량 약 ${need}MB, 남은 공간 ${avail}MB"
    [ "$avail" -gt "$((need + 2048))" ] || { echo "중단: 여유 공간이 부족합니다"; exit 1; }
  fi
fi

: > "$PLAN"
{
  echo "#!/bin/bash"
  echo "set -euo pipefail"
  echo "cd \"$DIR\""
} > "$UNDO"
RMDIRS=""

place() {
  local n="$1"; shift
  local sub="$1"; shift
  local first="$1"; shift
  for x in "${exts[@]}"; do
    local dst="$first"
    [ -n "$sub" ] && dst="$first/$sub"
    if [ -f "$n.$x" ]; then
      mv "$n.$x" "$dst/$n.$x"
      printf '%s.%s -> %s/\n' "$n" "$x" "$dst" >> "$PLAN"
      printf 'mv "%s/%s.%s" "%s.%s"\n' "$dst" "$n" "$x" "$n" "$x" >> "$UNDO"
    fi
    local src="$dst/$n.$x"
    for d in "$@"; do
      local dst2="$d"
      [ -n "$sub" ] && dst2="$d/$sub"
      cp "$src" "$dst2/$n.$x"
      printf '%s.%s -> %s/  (복사)\n' "$n" "$x" "$dst2" >> "$PLAN"
      printf 'rm -f "%s/%s.%s"\n' "$dst2" "$n" "$x" >> "$UNDO"
    done
  done
}

while IFS='|' read -r g s e accts; do
  case "$g" in ''|'#'*) continue ;; esac

  dirs=()
  handles=()
  acctnums=()
  for entry in $accts; do
    handles+=("${entry%%:*}")
    acctnums+=("$(pad "${entry##*:}")")
  done

  if [ "$MODE" = copy ]; then
    for h in "${handles[@]}"; do dirs+=("${g}_$h"); done
  else
    joined=""
    for h in "${handles[@]}"; do
      [ -n "$joined" ] && joined="$joined+"
      joined="$joined$h"
    done
    dirs=("${g}_$joined")
  fi

  for d in "${dirs[@]}"; do
    mkdir -p "$d/$ACCTDIR"
    RMDIRS="$RMDIRS \"$d/$ACCTDIR\" \"$d\""
  done

  for ((i = 10#$s; i <= 10#$e; i++)); do
    place "$(pad $i)" "" "${dirs[@]}"
  done

  for ((k = 0; k < ${#acctnums[@]}; k++)); do
    n="${acctnums[$k]}"
    if [ "$MODE" = copy ]; then
      target="${dirs[$k]}"
    else
      target="${dirs[0]}"
    fi
    for x in "${exts[@]}"; do
      dst="$target/$ACCTDIR"
      if [ -f "$n.$x" ]; then
        mv "$n.$x" "$dst/$n.$x"
        printf '%s.%s -> %s/\n' "$n" "$x" "$dst" >> "$PLAN"
        printf 'mv "%s/%s.%s" "%s.%s"\n' "$dst" "$n" "$x" "$n" "$x" >> "$UNDO"
      elif [ ! -f "$dst/$n.$x" ]; then
        src=""
        for d2 in "${dirs[@]}"; do
          [ -f "$d2/$ACCTDIR/$n.$x" ] && { src="$d2/$ACCTDIR/$n.$x"; break; }
        done
        [ -n "$src" ] || { echo "중단: $n.$x 원본을 찾지 못함"; exit 1; }
        cp "$src" "$dst/$n.$x"
        printf '%s.%s -> %s/  (복사)\n' "$n" "$x" "$dst" >> "$PLAN"
        printf 'rm -f "%s/%s.%s"\n' "$dst" "$n" "$x" >> "$UNDO"
      fi
    done
  done
done < "$MANIFEST"

{
  echo "for d in$RMDIRS; do"
  echo '  rm -f "$d"/*.webloc'
  echo '  rmdir "$d" 2>/dev/null || echo "  남김: $d (비어 있지 않음)"'
  echo "done"
  echo 'echo "되돌리기 완료"'
} >> "$UNDO"
chmod +x "$UNDO"

echo
echo "=== 결과 ==="
left=$(ls -1 2>/dev/null | sed -n 's/^\([0-9][0-9]*\)\.[^.]*$/\1/p' | wc -l | tr -d ' ')
[ "$left" -eq 0 ] && echo "  루트에 남은 사진 없음" || echo "  경고: 루트에 ${left}개 파일이 남았습니다"
for d in */; do
  d="${d%/}"
  case "$d" in .*) continue ;; esac
  p=$(find "$d" -maxdepth 1 -type f ! -name '.*' | wc -l | tr -d ' ')
  a=$(find "$d/$ACCTDIR" -maxdepth 1 -type f ! -name '.*' 2>/dev/null | wc -l | tr -d ' ')
  printf '  %-34s 인물 %s개  계정 %s개\n' "$d" "$p" "$a"
done
echo
echo "작업 내역: $PLAN"
echo "되돌리기: bash \"$UNDO\""
