# gh-route:hunk-review の [gh] wrapper に置く。`wrapper + [<gh の絶対 path>, 引数…]` の形で呼ばれる
# (private リポジトリの git fetch は `wrapper + [<git の絶対 path>, -c credential.helper=…, …]`)。
#   gh  … 先頭(basename が gh)を外し、gh の包み(ghBin)に引数をそのまま渡す。
#         remote の無い作業場所から持ち主の決まらない graphql の mutation(スレッドの resolve)は write にする。
#   git … GH_TOKEN が無ければ、read の App のトークンを渡して流す(credential helper の gh auth git-credential が使う)。
# home の ghtkn.nix と、flake の checks から使う。
{ lib, writeShellApplication, ghBin, ghtknBin, readApp }:
writeShellApplication {
  name = "gh-route";
  text = ''
    case "''${1:-}" in
      "") echo "gh-route: gh か git の path を先頭に置く(gh-route <gh|git> <引数…>)" >&2; exit 2 ;;
    esac
    prog=''${1##*/}
    case "$prog" in
      gh)
        shift
        # query= で始まる -f・-F の値が mutation のとき。-R が無く、作業場所に remote も無いので、持ち主を決められない
        if [ -z "''${GH_GHTKN:-}" ] && [ "''${1:-}" = api ]; then
          for a in "$@"; do
            q=''${a#query=}
            if [ "$q" != "$a" ]; then
              q=''${q#"''${q%%[![:space:]]*}"}
              case "$q" in mutation*) export GH_GHTKN=write ;; esac
            fi
          done
        fi
        exec ${lib.escapeShellArg ghBin} "$@" ;;
      git)
        if [ -n "''${GH_TOKEN:-}" ] || [ -n "''${GITHUB_TOKEN:-}" ]; then exec "$@"; fi
        exec ${lib.escapeShellArg ghtknBin} exec -e ${lib.escapeShellArg "GH_TOKEN:${readApp}"} -- "$@" ;;
      *)
        echo "gh-route: gh か git だけ扱う: $1" >&2; exit 2 ;;
    esac
  '';
}
