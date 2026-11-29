# git の credential helper の振り分けの試験。ghtkn は偽物(渡されたパスと GHTKN_GIT_APP を1行出すだけ)。
#   ghtkn-git-credential-test <helper>
helper=$1
fail=0
check() { # check <期待する出力> <パス> [GHTKN_GIT_APP] [操作]
  local want=$1 path=$2 app=${3:-} op=${4:-get} got
  got=$(printf 'protocol=https\nhost=github.com\npath=%s\n\n' "$path" | env -u GHTKN_GIT_APP ${app:+GHTKN_GIT_APP=$app} "$helper" "$op")
  if [ "$got" = "$want" ]; then
    printf 'ok    git %-30s %s %s -> %s\n' "$path" "$app" "$op" "${want:-(何も返さない)}"
  else
    printf 'FAIL  git %s %s %s: want=%s got=%s\n' "$path" "$app" "$op" "$want" "$got"
    fail=1
  fi
}
check 'ghtkn path=shiroinock/dotfiles.git app=' shiroinock/dotfiles.git
check 'ghtkn path=shiroinock/dotfiles.git app=' ShiroiNock/dotfiles.git
check '' stablyai/orca.git
check '' shiroinock-other/x.git
check 'ghtkn path=someone/fork.git app=shiroinock/git' someone/fork.git shiroinock/git
check '' shiroinock/dotfiles.git '' store
check '' shiroinock/dotfiles.git '' erase
exit "$fail"
