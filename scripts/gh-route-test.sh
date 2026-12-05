# gh-route の試験。gh と ghtkn は偽物。包みを通って、引数・標準入力・終わりのコードが崩れずに届くことと、App の振り分けを確かめる。
#   gh-route-test <gh-route>
route=$1
fail=0
work=$(mktemp -d)
export HOME=$work/home GIT_CONFIG_NOSYSTEM=1
mkdir -p "$HOME" "$work/cwd"
unset GH_TOKEN GITHUB_TOKEN GH_REPO GH_HOST GH_GHTKN

expect() { # expect <名前> <期待> <実際>
  if [ "$2" = "$3" ]; then printf 'ok    gh-route %s\n' "$1"
  else printf 'FAIL  gh-route %s\n  want: %s\n  got:  %s\n' "$1" "$2" "$3"; fail=1; fi
}

cd "$work/cwd"
out=$("$route" gh pr view 1 -R shiroinock/x </dev/null)
expect read $'ghtkn GH_TOKEN:shiroinock/read\ngh token=set\nargv=[pr][view][1][-R][shiroinock/x]' "$out"

out=$(printf '{"event":"COMMENT"}' | "$route" gh api -X POST repos/shiroinock/x/pulls/1/reviews --input -)
expect write-stdin $'ghtkn GH_TOKEN:shiroinock/write\ngh token=set\nargv=[api][-X][POST][repos/shiroinock/x/pulls/1/reviews][--input][-]\nstdin={"event":"COMMENT"}' "$out"

out=$("$route" gh pr comment 1 -R shiroinock/x -b 'a  b' '' </dev/null)
expect args-kept $'ghtkn GH_TOKEN:shiroinock/write\ngh token=set\nargv=[pr][comment][1][-R][shiroinock/x][-b][a  b][]' "$out"

FAKE_GH_EXIT=7 "$route" gh pr view 1 -R shiroinock/x </dev/null >/dev/null
expect exit-code 7 "$?"

"$route" pr view 1 </dev/null >/dev/null 2>&1
expect no-gh-arg 2 "$?"

exit $fail
