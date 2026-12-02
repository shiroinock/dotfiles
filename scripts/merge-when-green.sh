# watch-prs で落ち着いた PR のうち、開いていて失敗した検査が無いものを
# マージコミットでマージする。それ以外はマージせずに理由を出す。
#   merge-when-green [-t 分] PR ...
#   -t  watch-prs の期限(既定 15 分)
usage="使い方: merge-when-green [-t 分] PR ..."
pass=()
while getopts t: opt; do
  case "$opt" in
    t) pass+=(-t "$OPTARG") ;;
    *) echo "$usage" >&2; exit 2 ;;
  esac
done
shift $((OPTIND - 1))
[ $# -gt 0 ] || { echo "$usage" >&2; exit 2; }

watch-prs "${pass[@]}" -r "" "$@" | while IFS= read -r line; do
  read -r s state _ failures _ <<<"$line"
  case "$state" in
    DONE | TIMEOUT\(*) echo "$line"; continue ;;
  esac
  why=""
  if [[ "$state" != OPEN ]]; then
    why="開いていない"
  elif [[ "$failures" != 'fail=[]' ]]; then
    why="落ちた検査がある"
  fi
  if [ -n "$why" ]; then
    echo "$s マージしない:$why:${line#* }"
  elif out=$(gh pr merge "${s#*#}" -R "${s%#*}" --merge 2>&1); then
    echo "$s マージした"
  else
    echo "$s マージできなかった:$(tail -1 <<<"$out")"
  fi
done
