# gh の包みの判定の試験。gh と ghtkn は偽物(呼ばれ方を1行出すだけ)なので、本物のトークンも GitHub も使わない。
#   gh-ghtkn-test <包みの gh>
# 偽の ghtkn は「ghtkn <-e の値>」を出してから、偽の gh を GH_TOKEN 付きで流す。偽の gh は「gh token=<set|unset>」を出す。
# 期待する結果は、どの経路になったか:ghtkn の app 名(none・read・write)か、gh(今の OAuth のまま)。
wrapper=$1
fail=0
work=$(mktemp -d)
export HOME=$work/home GIT_CONFIG_NOSYSTEM=1
mkdir -p "$HOME"
git config --global init.defaultBranch main

mkrepo() { # mkrepo <dir> <remote名=URL>...
  local d=$work/$1; shift
  git init -q "$d"
  for r in "$@"; do git -C "$d" remote add "${r%%=*}" "${r#*=}"; done
}
mkrepo mine origin=https://github.com/shiroinock/dotfiles.git
mkrepo mine-ssh origin=git@github.com:shiroinock/dotfiles.git
mkrepo fork origin=https://github.com/shiroinock/orca.git upstream=https://github.com/stablyai/orca.git
mkrepo fork-default origin=https://github.com/shiroinock/orca.git upstream=https://github.com/stablyai/orca.git
git -C "$work/fork-default" config remote.origin.gh-resolved base
mkrepo other origin=https://github.com/stablyai/orca.git
mkrepo ghe origin=https://ghe.example.com/shiroinock/x.git
mkrepo gitlab-up origin=https://github.com/shiroinock/x.git upstream=https://gitlab.com/someone/x.git
mkrepo mine-ssh-user origin=ssh://git@github.com:22/shiroinock/dotfiles.git
mkrepo mine-https-user origin=https://user@github.com/shiroinock/dotfiles.git
mkrepo mine-scp-user origin=deploy@github.com:shiroinock/dotfiles.git
mkrepo mine-ssh-host origin=ssh://git@ssh.github.com:443/shiroinock/dotfiles.git
mkrepo mine-git-proto origin=git://github.com/shiroinock/dotfiles.git
mkrepo mine-scp-nouser origin=github.com:shiroinock/dotfiles.git
mkrepo gitlab origin=https://gitlab.com/someone/x.git
mkdir -p "$work/nogit"

# check <期待> <場所> [VAR=値 ...] -- <gh の引数...>
check() {
  local want=$1 dir=$2; shift 2
  local envs=()
  while [ "$1" != -- ]; do envs+=("$1"); shift; done
  shift
  local out got
  out=$(cd "$work/$dir" && env -u GH_TOKEN -u GITHUB_TOKEN -u GH_REPO -u GH_HOST -u GH_GHTKN "${envs[@]}" "$wrapper" "$@" 2>/dev/null)
  case "$out" in
    "ghtkn GH_TOKEN:shiroinock/"*$'\n'"gh token=set") got=${out#ghtkn GH_TOKEN:shiroinock/}; got=${got%%$'\n'*} ;;
    "gh token=unset" | "gh token=set") got=gh ;;
    *) got="?($out)" ;;
  esac
  if [ "$got" = "$want" ]; then
    printf 'ok    %-5s %-12s %s %s\n' "$want" "$dir" "${envs[*]}" "$*"
  else
    printf 'FAIL  want=%s got=%s  %-12s %s %s\n' "$want" "$got" "$dir" "${envs[*]}" "$*"
    fail=1
  fi
}

# --- 読む操作は read、書く操作は write(持ち主が shiroinock) ---
check read  mine -- pr view 12
check read  mine -- pr list --state open
check read  mine -- pr checks 12
check read  mine -- pr diff 12
check read  mine -- pr status
check read  mine -- pr checkout 12
check read  mine -- issue list
check read  mine -- issue view 3
check read  mine -- run list
check read  mine -- run view 123 --log-failed
check read  mine -- run watch 123
check read  mine -- workflow list
check read  mine -- release list
check read  mine -- label list
check read  mine -- repo view
check write mine -- pr create --draft --title t --body b
check write mine -- pr edit 12 --body-file f
check write mine -- pr merge 12 --merge
check write mine -- pr comment 12 --body hi
check write mine -- pr review 12 --approve
check write mine -- pr ready 12
check write mine -- issue create --title t --body b
check write mine -- issue comment 3 --body hi
check write mine -- run rerun 123 --failed
check write mine -- workflow run ci.yml
check write mine -- release create v1
check write mine -- label create bug
check read  mine -- repo sync

# --- gh api ---
check read  mine -- api repos/shiroinock/dotfiles/pulls
check read  mine -- api /repos/shiroinock/dotfiles/pulls/1/comments --paginate
check read  mine -- api 'repos/{owner}/{repo}/pulls'
check read  mine -- api -X GET repos/shiroinock/dotfiles/issues -f state=open
check read  mine -- api --method=GET repos/shiroinock/dotfiles/issues -f state=open
check read  mine -- api --method=GET search/issues -f q=x
check write mine -- api -X POST repos/shiroinock/dotfiles/issues -f title=t
check write mine -- api -XPATCH repos/shiroinock/dotfiles/pulls/1 -f body=b
check write mine -- api --method DELETE repos/shiroinock/dotfiles/git/refs/heads/x
check write mine -- api repos/shiroinock/dotfiles/issues -f title=t
check write mine -- api repos/shiroinock/dotfiles/issues -Ftitle=t
check write mine -- api repos/shiroinock/dotfiles/pulls/1/reviews --input body.json
check read  mine -- api graphql -f 'query=query { viewer { login } }'
check read  mine -- api graphql -f 'query={ viewer { login } }'
check write mine -- api graphql -f 'query=mutation { addStar(input:{}) { clientMutationId } }'
check none  mine -- api graphql -F query=@q.graphql
check none  mine -- api -X FOO repos/shiroinock/dotfiles
check read  mine -- api user
check read  mine -- api /user/installations
check read  mine -- api notifications
check read  mine -- api repos/stablyai/orca/pulls
check read  mine -- api https://api.github.com/repos/stablyai/orca/pulls
check none  mine -- api -X POST repos/stablyai/orca/issues -f title=t
check none  mine -- api -X POST user/repos -f name=x
check read  mine -- api 'repos/:owner/:repo/issues'
check none  mine -- api graphql -f 'query=query A { viewer { login } } mutation B { x }' -f operationName=A
check none  mine -- api graphql -f 'query=mutation { x }' --input payload.json
check none  mine -- api graphql -f 'query=query { a } mutation { x }'

# --- 決められないものは none ---
check none  mine -- some-extension foo
check none  mine -- pr frobnicate 1
check read  mine -- co 12

# --- App に載せない・gh だけで済むもの ---
check gh    mine -- auth status
check gh    mine -- auth git-credential get
check gh    mine -- config get git_protocol
check none  mine -- secret set FOO
check none  mine -- variable list
check none  mine -- gist create f
check read  mine -- search prs --author @me
check read  mine -- status
check none  mine -- repo create x --private
check none  mine -- repo edit --enable-auto-merge
check gh    mine -- pr view --help
check gh    mine -- --version
check gh    mine --

# --- 持ち主の決め方 ---
check read  mine-ssh -- pr list
check read  other    -- pr list
check none  other    -- pr create --title t
check read  fork     -- pr list
check none  fork     -- pr create --title t
check write fork-default -- pr create --title t
check write gitlab-up -- pr create --title t
check gh    gitlab   -- pr list
check read  fork-default -- pr list
check read  nogit    -- pr list
check none  nogit    -- pr create --title t
check read  nogit    -- pr view 1 -R shiroinock/dotfiles
check read  nogit    -- pr view 1 --repo shiroinock/dotfiles
check read  nogit    -- pr view 1 --repo=shiroinock/dotfiles
check read  nogit    -- pr view 1 -Rshiroinock/dotfiles
check read  nogit    -- pr view 1 -R github.com/shiroinock/dotfiles
check read  nogit    -- pr view 1 -R https://github.com/shiroinock/dotfiles
check read  nogit    -- pr view 1 -R ShiroiNock/dotfiles
check read  mine     -- pr view 1 -R stablyai/orca
check none  mine     -- pr merge 1 -R stablyai/orca
check write other    -- pr comment 12 --body '-Rstablyai/orca' -R shiroinock/dotfiles
check none  mine     -- pr comment 12 -R shiroinock/dotfiles -R stablyai/orca
check gh    mine     -- pr view 1 -R ghe.example.com/shiroinock/x
check write other    -- pr merge 1 -R shiroinock/dotfiles
check read  nogit    -- pr view https://github.com/shiroinock/dotfiles/pull/1
check read  mine     -- pr view https://github.com/stablyai/orca/pull/1
check none  mine     -- pr comment https://github.com/stablyai/orca/pull/1 --body x
check none  mine     GH_REPO=shiroinock/dotfiles -- pr comment https://github.com/stablyai/orca/pull/1 --body x
check write other    GH_REPO=stablyai/orca -- pr comment https://github.com/shiroinock/dotfiles/pull/1 --body x
check none  mine     GH_REPO=shiroinock/dotfiles -- api -X POST repos/stablyai/orca/issues
check read  mine     -- issue view https://github.com/stablyai/orca/issues/2
check read  other    -- pr checkout https://github.com/shiroinock/dotfiles/pull/1
check write mine     -- pr comment 12 --body https://github.com/stablyai/orca/pull/1
check read  nogit    -- repo view shiroinock/dotfiles
check read  nogit    -- repo view dotfiles
check read  nogit    -- repo clone shiroinock/dotfiles
check read  mine     -- repo clone stablyai/orca
check read  nogit    -- repo list
check read  nogit    -- repo list stablyai
check read  nogit    GH_REPO=shiroinock/dotfiles -- pr list
check read  mine     GH_REPO=stablyai/orca -- pr list
check none  mine     GH_REPO=stablyai/orca -- pr create --title t
check gh    ghe      -- pr list

# --- 環境変数 ---
check gh    mine GH_TOKEN=x -- pr create --title t
check gh    mine GITHUB_TOKEN=x -- pr list
check gh    mine GH_GHTKN=off -- pr list
check gh    mine GH_HOST=ghe.example.com -- pr list
check write mine-ssh-user -- pr create --title t
check write mine-https-user -- pr create --title t
check write mine-scp-user -- pr create --title t
check read  ghe -- search prs foo
check read  ghe -- status
check read  ghe -- api graphql -f 'query=query { viewer { login } }'
check gh    ghe -- pr list
check gh    mine -- api --hostname ghe.example.com user
check gh    mine -- api --hostname=ghe.example.com user
check read  mine -- api --hostname github.com user
check read  mine -- repo sync -s stablyai/orca
check write mine -- repo sync shiroinock/orca
check read  fork -- repo sync
check none  mine -- pr review -a https://github.com/stablyai/orca/pull/1
check read  mine -- pr checkout -f https://github.com/stablyai/orca/pull/1
check write mine -- release create -p v1
check none  mine -- label create -f x -R stablyai/orca
check none  mine -- cache delete -a -R stablyai/orca
check read  mine -- run list -a -R stablyai/orca
check write mine-scp-nouser -- pr create --title t
check none  mine -- pr create -f -R stablyai/orca
check write fork -- pr create -f -R shiroinock/orca
check read  mine -- api https://api.github.com/graphql -f 'query=query { viewer { login } }'
check none  mine -- label clone -f shiroinock/dotfiles -R stablyai/orca
check read  mine -- co -f -R stablyai/orca 12
check write mine-ssh-host -- pr create --title t
check write mine-git-proto -- pr create --title t
check write mine -- pr comment 1 --body --hostname -F x
check read  mine GH_TOKEN=x GH_GHTKN_WRAPPED=1 -- pr view 12
check none  mine GH_TOKEN=x GH_GHTKN_WRAPPED=1 -- some-extension foo
check gh    mine GH_TOKEN=x -- pr view 12
check gh    mine -- __complete pr ''
check read  mine GH_HOST=github.com -- pr list
check write mine GH_GHTKN=write -- some-extension
check none  mine GH_GHTKN=none -- pr create --title t
check write other GH_GHTKN=write -- pr create --title t

# none のときは gh-upstream を案内する(標準エラー)。read・write のときは何も出さない
hint=$(cd "$work/other" && "$wrapper" pr create --title 't t' 2>&1 >/dev/null)
if [[ $hint == *"gh-upstream pr create --title t\\ t"* ]]; then echo "ok    hint(none)"; else echo "FAIL  hint(none): $hint"; fail=1; fi
hint=$(cd "$work/mine" && "$wrapper" pr create --title t 2>&1 >/dev/null)
if [ -z "$hint" ]; then echo "ok    hint(write)"; else echo "FAIL  hint(write): $hint"; fail=1; fi

# 引数はそのまま gh に渡る(空白・引用符・空の引数も)
out=$(cd "$work/mine" && GH_GHTKN_ARGV=1 "$wrapper" pr comment 1 --body 'a  "b" $c' '' 2>/dev/null)
want=$'ghtkn GH_TOKEN:shiroinock/write\ngh token=set\nargv=[pr][comment][1][--body][a  "b" $c][]'
if [ "$out" = "$want" ]; then echo "ok    argv"; else echo "FAIL  argv: $out"; fail=1; fi

rm -rf "$work"
exit "$fail"
