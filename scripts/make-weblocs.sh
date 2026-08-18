#!/bin/bash
set -euo pipefail

usage() {
  echo "사용법: make-weblocs.sh <분류된폴더> [베이스주소=https://x.com/]"
  echo "  하위 폴더 이름 NN_아이디 에서 아이디를 뽑아 계정 폴더에 바로가기를 만든다."
  echo "  NN_아이디a+아이디b 처럼 + 로 이어진 이름은 각각 하나씩 만든다."
  exit 1
}

DIR="${1:-}"
[ -n "$DIR" ] && [ -d "$DIR" ] || usage
DIR="$(cd "$DIR" && pwd)"
BASE="${2:-https://x.com/}"
ACCTDIR="_계정"

cd "$DIR"

made=0
for d in */; do
  d="${d%/}"
  case "$d" in .*) continue ;; esac
  [ -d "$d/$ACCTDIR" ] || continue
  rest="${d#*_}"
  [ "$rest" = "$d" ] && continue
  IFS='+' read -ra handles <<< "$rest"
  for h in "${handles[@]}"; do
    [ -n "$h" ] || continue
    f="$d/$ACCTDIR/@$h.webloc"
    cat > "$f" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>URL</key>
	<string>${BASE}${h}</string>
</dict>
</plist>
EOF
    made=$((made + 1))
  done
done

[ "$made" -gt 0 ] || { echo "중단: 대상 폴더를 찾지 못했습니다"; exit 1; }

echo "=== 검사 ==="
bad=0
while IFS= read -r f; do
  plutil -lint "$f" >/dev/null 2>&1 || { echo "  형식 오류: $f"; bad=1; }
  url=$(plutil -extract URL raw "$f" 2>/dev/null || true)
  h=$(basename "$f" .webloc); h="${h#@}"
  [ "$url" = "${BASE}${h}" ] || { echo "  주소 불일치: $f -> $url"; bad=1; }
done < <(find . -name "*.webloc")

[ "$bad" -eq 0 ] && echo "  ${made}개 전부 유효하고 폴더 이름과 일치" || exit 1

echo
echo "완료: 바로가기 ${made}개"
echo "전부 지우려면: find \"$DIR\" -name '*.webloc' -delete"
