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

# hunk-review は gh を絶対 path に解決して渡す
out=$("$route" /nix/store/x-gh/bin/gh pr view 1 -R shiroinock/x </dev/null)
expect abs-gh $'ghtkn GH_TOKEN:shiroinock/read\ngh token=set\nargv=[pr][view][1][-R][shiroinock/x]' "$out"

# remote の無い作業場所からの graphql の mutation(スレッドの resolve)は write
out=$("$route" /nix/store/x-gh/bin/gh api --hostname github.com graphql -f 'query=mutation($threadId:ID!){x}' -f threadId=T </dev/null)
expect graphql-mutation $'ghtkn GH_TOKEN:shiroinock/write\ngh token=set\nargv=[api][--hostname][github.com][graphql][-f][query=mutation($threadId:ID!){x}][-f][threadId=T]' "$out"

# 読む query は read のまま(write に上げない)
out=$("$route" gh api --hostname github.com graphql -f 'query=query($o:String!){x}' </dev/null)
expect graphql-query $'ghtkn GH_TOKEN:shiroinock/read\ngh token=set\nargv=[api][--hostname][github.com][graphql][-f][query=query($o:String!){x}]' "$out"

# private リポジトリの git fetch:read の App のトークンで git を流す(偽の git)
mkdir -p "$work/bin"
cat >"$work/bin/git" <<'FAKE'
#!/bin/sh
if [ -n "${GH_TOKEN:-}" ]; then echo "git token=set"; else echo "git token=unset"; fi
printf 'argv='; printf '[%s]' "$@"; echo
FAKE
chmod +x "$work/bin/git"
out=$("$route" "$work/bin/git" -c credential.helper= fetch --quiet -- https://github.com/o/r.git +refs/heads/main:x </dev/null)
expect git-fetch $'ghtkn GH_TOKEN:shiroinock/read\ngit token=set\nargv=[-c][credential.helper=][fetch][--quiet][--][https://github.com/o/r.git][+refs/heads/main:x]' "$out"
out=$(GH_TOKEN=t "$route" "$work/bin/git" fetch </dev/null)
expect git-fetch-token $'git token=set\nargv=[fetch]' "$out"

out=$(GITHUB_TOKEN=t "$route" "$work/bin/git" fetch </dev/null)
expect git-fetch-github-token $'git token=unset\nargv=[fetch]' "$out"

"$route" /bin/ls </dev/null >/dev/null 2>&1
expect other-prog 2 "$?"

FAKE_GH_EXIT=7 "$route" gh pr view 1 -R shiroinock/x </dev/null >/dev/null
expect exit-code 7 "$?"

"$route" pr view 1 </dev/null >/dev/null 2>&1
expect no-gh-arg 2 "$?"

exit $fail
