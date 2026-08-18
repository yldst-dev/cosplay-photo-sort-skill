#!/bin/bash
set -euo pipefail

usage() {
  echo "사용법: verify-groups.sh <사진폴더> <구성표>"
  echo
  echo "구성표 한 줄 형식:  그룹번호|시작|끝|아이디:계정번호 아이디:계정번호"
  echo "  01|1|7|handle_a:8 handle_b:9"
  echo "  02|10|13|handle_c:14"
  echo
  echo "시작~끝은 인물 사진 번호, 계정번호는 그 사람 계정 화면 사진 번호다."
  exit 1
}

DIR="${1:-}"
MANIFEST="${2:-}"
[ -n "$DIR" ] && [ -d "$DIR" ] && [ -n "$MANIFEST" ] && [ -f "$MANIFEST" ] || usage
DIR="$(cd "$DIR" && pwd)"
MANIFEST="$(cd "$(dirname "$MANIFEST")" && pwd)/$(basename "$MANIFEST")"

command -v exiftool >/dev/null || { echo "중단: exiftool 이 필요합니다"; exit 1; }

cd "$DIR"

bases=()
while IFS= read -r b; do
  [ -n "$b" ] && bases+=("$b")
done < <(ls -1 2>/dev/null | sed -n 's/^\([0-9][0-9]*\)\.[^.]*$/\1/p' | sort -u)

TOTAL=${#bases[@]}
[ "$TOTAL" -gt 0 ] || { echo "중단: 번호로 된 사진이 없습니다. 먼저 rename-sequential.sh 를 돌리십시오"; exit 1; }
WIDTH=${#bases[0]}
pad() { printf "%0${WIDTH}d" "$((10#$1))"; }

fail=0

echo "=== 1. 확장자 짝 검사 ==="
ref=$(ls -1 "${bases[0]}".* | sed 's/.*\.//' | sort | tr '\n' ' ')
for b in "${bases[@]}"; do
  cur=$(ls -1 "$b".* | sed 's/.*\.//' | sort | tr '\n' ' ')
  [ "$cur" = "$ref" ] || { echo "  짝 불일치 $b: [$cur] 기준 [$ref]"; fail=1; }
done
[ "$fail" -eq 0 ] && echo "  ${TOTAL}장 모두 [$ref] 로 동일"

echo
echo "=== 2. 구성표 배정 검사 ==="
covered=""
groups=""
while IFS='|' read -r g s e accts; do
  case "$g" in ''|'#'*) continue ;; esac
  last=$((10#$e))
  for ((i = 10#$s; i <= 10#$e; i++)); do covered="$covered $(pad $i)"; done
  for entry in $accts; do
    a="${entry##*:}"
    covered="$covered $(pad $a)"
    [ "$((10#$a))" -gt "$last" ] && last=$((10#$a))
  done
  groups="$groups $g:$(pad $s):$(pad $last)"
done < "$MANIFEST"

for b in "${bases[@]}"; do
  c=$(printf '%s\n' $covered | grep -cx "$b" || true)
  if [ "$c" -eq 0 ]; then echo "  누락 $b: 어느 그룹에도 없음"; fail=1
  elif [ "$c" -gt 1 ]; then echo "  중복 $b: ${c}개 그룹에 걸침"; fail=1; fi
done
[ "$fail" -eq 0 ] && echo "  ${TOTAL}장 모두 정확히 한 그룹에 배정됨"

echo
echo "=== 3. 촬영 시각 간격 검사 ==="
TMP=$(mktemp)
trap 'rm -f "$TMP" "$TMP.g"' EXIT
for b in "${bases[@]}"; do
  rep=$(ls -1 "$b".[jJ][pP][gG] "$b".[jJ][pP][eE][gG] 2>/dev/null | head -1 || true)
  [ -n "$rep" ] || rep=$(ls -1 "$b".* | head -1)
  t=$(exiftool -q -q -d "%s" -p '$DateTimeOriginal' "$rep" 2>/dev/null || true)
  [ -n "$t" ] || t=$(stat -f %m "$rep")
  printf '%s %s\n' "$b" "$t" >> "$TMP"
done
printf '%s\n' $groups | tr ':' ' ' > "$TMP.g"

awk '
NR==FNR { t[$1]=$2; n[FNR]=$1; cnt=FNR; next }
{ gname[FNR]=$1; gfirst[FNR]=$2; glast[FNR]=$3; gcnt=FNR }
END {
  for (i=1; i<=gcnt; i++) for (j=1; j<=cnt; j++)
    if (n[j] >= gfirst[i] && n[j] <= glast[i]) grp[n[j]]=i

  maxin=-1; minb=-1
  for (i=2; i<=cnt; i++) {
    d = t[n[i]] - t[n[i-1]]
    if (grp[n[i]] == grp[n[i-1]]) {
      if (d > maxin) { maxin=d; maxpair=n[i-1] "->" n[i] }
    } else {
      printf "  %s -> %s : %5d초   그룹 %s 에서 %s 으로\n", n[i-1], n[i], d, gname[grp[n[i-1]]], gname[grp[n[i]]]
      if (minb < 0 || d < minb) { minb=d; minpair=n[i-1] "->" n[i] }
    }
  }
  print ""
  if (gcnt < 2) { print "  그룹이 하나뿐이라 경계 검사를 건너뜁니다."; exit 0 }
  if (maxin < 0) { print "  그룹마다 사진이 한 장뿐이라 내부 간격을 잴 수 없습니다."; exit 0 }
  printf "  그룹 안 최대 간격  : %5d초  (%s)\n", maxin, maxpair
  printf "  그룹 경계 최소 간격: %5d초  (%s)\n", minb, minpair
  print ""
  if (minb > maxin) {
    printf "  판정: 경계가 내부보다 %.1f배 넓음. 구간 나눔이 촬영 흐름과 일치.\n", minb / (maxin > 0 ? maxin : 1)
  } else {
    print "  판정: 경계 간격이 내부 간격보다 좁은 곳이 있음. 그 구간을 다시 보십시오."
    exit 3
  }
}' "$TMP" "$TMP.g" || fail=1

echo
if [ "$fail" -eq 0 ]; then
  echo "전체 통과. classify.sh 로 진행해도 됩니다."
else
  echo "문제가 있습니다. 위 항목을 고친 뒤 다시 실행하십시오."
  exit 1
fi
