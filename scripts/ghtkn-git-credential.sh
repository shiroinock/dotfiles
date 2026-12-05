# git の credential helper(github.com の節に置く)。持ち主が GHTKN_OWNER(大文字・小文字を問わない)のときと、
# GHTKN_GIT_APP があるときだけ ghtkn git-credential に渡す。前に GHTKN・GHTKN_OWNER を Nix が書き足す。
# ほかの持ち主には何も返さない:公開のリポジトリの fetch は認証なしで通り、push は断られる(gh のログインに落とさない)。
# ghtkn は持ち主が git_owner に当たらないと既定の App(none)のトークンを返し、git はそこで止まって次の helper に進まないので、
# ここで振り分ける。git_owner の照合は大文字・小文字を区別するので、渡すパスの持ち主は小文字にそろえる。
[ "${1:-}" = get ] || exit 0
out=""
owner=""
while IFS= read -r line; do
  case "$line" in
    path=*)
      p=${line#path=}
      owner=${p%%/*}
      if [ "${owner,,}" = "${GHTKN_OWNER,,}" ]; then
        line="path=${owner,,}${p#"$owner"}"
      fi ;;
  esac
  out+="$line"$'\n'
done
if [ "${owner,,}" = "${GHTKN_OWNER,,}" ] || [ -n "${GHTKN_GIT_APP:-}" ]; then
  exec "$GHTKN" git-credential "$@" <<<"$out"
fi
exit 0
