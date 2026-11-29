# gh の包み。持ち主が GHTKN_OWNER のリポジトリへの操作だけ、ghtkn の GitHub App の短命のトークンで gh を流す。
# 前に GH・GHTKN・GHTKN_OWNER・GHTKN_APP_{NONE,READ,WRITE} を Nix が書き足す(gh-ghtkn.nix)。
#
# 決め方(上から順に):
#   1. GH_TOKEN・GITHUB_TOKEN のどちらかが空でない(CI など)        → gh をそのまま
#   2. GH_GHTKN=off                                                    → gh をそのまま
#   3. 部分コマンドから、読み書きを決める
#        gh だけで済む・App の権限に無い(auth・config・gist・secret …) → gh をそのまま
#        読む / 書く / 決められない                                  → read / write / none
#   4. 対象の持ち主を決める(-R・GH_REPO・引数の URL・repo の位置引数・api のパス・git の remote)
#        持ち主が GHTKN_OWNER でない、決まらない、github.com でない   → gh をそのまま(今の OAuth のログイン)
#   5. ghtkn exec -e GH_TOKEN:<app> -- gh …
# GH_GHTKN=read|write|none で App を決め打ちできる(持ち主の判定は飛ばさない)。
# GH_GHTKN_DEBUG=1 で、決めた経路を標準エラーに1行出す(トークンは出さない)。

debug() {
  if [ "${GH_GHTKN_DEBUG:-}" = 1 ]; then
    printf 'gh-ghtkn: %s\n' "$*" >&2
  fi
}

args=("$@")

run_plain() {
  debug "route=gh reason=$1"
  exec "$GH" "${args[@]}"
}

# 1・2
if [ -n "${GH_TOKEN:-}" ] || [ -n "${GITHUB_TOKEN:-}" ]; then
  run_plain token-in-env
fi
if [ "${GH_GHTKN:-}" = off ]; then
  run_plain GH_GHTKN=off
fi
if [ -n "${GH_HOST:-}" ] && [ "${GH_HOST,,}" != github.com ]; then
  run_plain GH_HOST
fi

# 値を取るフラグ(部分コマンドを探すときと、位置引数を拾うときに、値を飛ばすため)。
# gh の各コマンドで値を取るものの和。コマンドによって値を取らない短いフラグ(pr view -w、pr merge -m・-r・-s など)は入れない。
# 見落としても、向き先の取り違えは「App のトークンが他人のリポジトリで断られる」か「OAuth のまま」のどちらかで、権限は広がらない。
takes_value() {
  case "$1" in
    -R | --repo | -X | --method | -H | --header | -f | --raw-field | -F | --field | --input | \
      -q | --jq | -t | --template | --hostname | -p | --preview | --cache | \
      -b | --body | --body-file | -T | --title | -B | --base | --head | -a | --assignee | \
      -l | --label | --milestone | --reviewer | -A | --author | --state | \
      -L | --limit | -S | --search | --json | --workflow | --user | --commit | \
      --event | --name | -D | --dir | -O | --output | --app | --pattern | \
      --notes | --notes-file | --target | --tag | --discussion-category | --match-head-commit | \
      --subject | --branch | --ref | --job | --attempt | --interval | --exit-status-code | \
      --add-label | --remove-label | --add-assignee | --remove-assignee | --add-reviewer | \
      --remove-reviewer | --add-project | --remove-project | --sort | --order | --source | \
      --visibility | --description | --homepage | --color | --key | --format | --created | \
      --status | --reason | --assignee-me | --mention | --merge-method)
      return 0 ;;
  esac
  return 1
}

# 位置引数(フラグとその値を除いたもの)を pos に集める。最初の2つが部分コマンド。
pos=()
i=0
while [ "$i" -lt "${#args[@]}" ]; do
  a=${args[$i]}
  case "$a" in
    --) pos+=("${args[@]:$((i + 1))}"); break ;;
    --*=*) ;;
    -h | --help | --version) run_plain help ;;
    -*)
      if takes_value "$a"; then i=$((i + 1)); fi ;;
    *) pos+=("$a") ;;
  esac
  i=$((i + 1))
done

group=${pos[0]:-}
verb=${pos[1]:-}

# --- 3. 読み書き ---
# 出力:read・write・none(決められない)・plain(gh だけで済む・App の権限に無い)
classify_api() {
  local method="" has_body=0 endpoint="" j=1 a v query=""
  # 位置引数は pos[1] が endpoint
  endpoint=${pos[1]:-}
  while [ "$j" -lt "${#args[@]}" ]; do
    a=${args[$j]}
    v=${args[$((j + 1))]:-}
    case "$a" in
      -X | --method) method=$v; j=$((j + 1)) ;;
      -X*) method=${a#-X} ;;
      --method=*) method=${a#--method=} ;;
      -f | -F | --field | --raw-field) has_body=1; [[ $v == query=* ]] && query=${v#query=}; j=$((j + 1)) ;;
      -f* | -F*) has_body=1; v=${a:2}; [[ $v == query=* ]] && query=${v#query=} ;;
      --field=* | --raw-field=*) has_body=1; v=${a#*=}; [[ $v == query=* ]] && query=${v#query=} ;;
      --input | --input=*) has_body=1; [ "$a" = --input ] && j=$((j + 1)) ;;
      *) if takes_value "$a"; then j=$((j + 1)); fi ;;
    esac
    j=$((j + 1))
  done
  method=${method^^}
  endpoint=${endpoint#/}
  if [ "$endpoint" = graphql ]; then
    # GraphQL はいつも POST。本文の query の頭が query か { なら読む、mutation なら書く。
    # ファイル(-F query=@…)や標準入力からの本文は中身が見えないので決めない。
    query=${query#"${query%%[![:space:]]*}"}
    case "$query" in
      mutation*) echo write ;;
      query* | "{"*) echo read ;;
      *) echo none ;;
    esac
    return
  fi
  if [ -n "$method" ]; then
    case "$method" in
      GET | HEAD) echo read ;;
      POST | PUT | PATCH | DELETE) echo write ;;
      *) echo none ;;
    esac
  elif [ "$has_body" = 1 ]; then
    echo write    # gh api は本文があれば POST にする
  else
    echo read
  fi
}

classify() {
  case "$group" in
    "" | help | version | auth | config | alias | extension | ext | completion | browse | \
      gist | codespace | cs | project | org | ssh-key | gpg-key | secret | variable | search | status | \
      attestation | ruleset | rs | copilot | agent-task | preview | accessibility | a11y | credits)
      echo plain; return ;;
  esac
  case "$group:$verb" in
    pr:view | pr:list | pr:ls | pr:checks | pr:diff | pr:status | pr:checkout) echo read ;;
    pr:create | pr:new | pr:edit | pr:merge | pr:close | pr:reopen | pr:comment | pr:review | pr:ready | \
      pr:lock | pr:unlock | pr:update-branch | pr:revert) echo write ;;
    issue:view | issue:list | issue:ls | issue:status) echo read ;;
    issue:create | issue:new | issue:edit | issue:close | issue:reopen | issue:comment | issue:delete | \
      issue:transfer | issue:pin | issue:unpin | issue:lock | issue:unlock | issue:develop) echo write ;;
    run:view | run:list | run:ls | run:watch | run:download) echo read ;;
    run:rerun | run:cancel | run:delete) echo write ;;
    workflow:view | workflow:list | workflow:ls) echo read ;;
    workflow:run | workflow:enable | workflow:disable) echo write ;;
    release:view | release:list | release:ls | release:download | release:verify | release:verify-asset) echo read ;;
    release:create | release:new | release:edit | release:delete | release:delete-asset | release:upload) echo write ;;
    label:list | label:ls) echo read ;;
    label:create | label:edit | label:delete | label:clone) echo write ;;
    cache:list | cache:ls) echo read ;;
    cache:delete) echo write ;;
    repo:view | repo:clone | repo:list | repo:ls | repo:set-default) echo read ;;
    repo:sync) echo write ;;
    # 管理の権限(Administration)が要るもの、持ち主のリポジトリの外を作るものは App に載せない
    repo:create | repo:new | repo:fork | repo:edit | repo:delete | repo:rename | repo:archive | \
      repo:unarchive | repo:deploy-key | repo:autolink | repo:gitignore | repo:license) echo plain ;;
    api:*) classify_api ;;
    *) echo none ;;
  esac
}

mode=$(classify)
if [ "$mode" = plain ]; then
  run_plain "command=$group${verb:+:$verb}"
fi
mode_reason="command"
case "${GH_GHTKN:-}" in
  read | write | none) mode=$GH_GHTKN; mode_reason="GH_GHTKN" ;;
esac

# --- 4. 持ち主 ---
owner=""
owner_from=""

# OWNER/REPO・HOST/OWNER/REPO・URL から持ち主を出す。github.com でなければ "!"(gh をそのまま)。
owner_of_repo_ref() {
  local r=$1 host rest
  case "$r" in
    https://* | http://*)
      rest=${r#*://}; host=${rest%%/*}; rest=${rest#*/} ;;
    git@*:*)
      host=${r#git@}; host=${host%%:*}; rest=${r#*:} ;;
    ssh://*)
      rest=${r#ssh://}; rest=${rest#*@}; host=${rest%%/*}; rest=${rest#*/} ;;
    */*/*)
      host=${r%%/*}; rest=${r#*/} ;;
    */*)
      host=github.com; rest=$r ;;
    *)
      return 1 ;;
  esac
  host=${host,,}
  if [ "$host" != github.com ] && [ "$host" != www.github.com ]; then
    echo "!"; return 0
  fi
  [ -n "${rest%%/*}" ] || return 1
  echo "${rest%%/*}"
}

# -R / --repo
j=0
while [ "$j" -lt "${#args[@]}" ]; do
  a=${args[$j]}
  case "$a" in
    --) break ;;
    -R | --repo) owner=$(owner_of_repo_ref "${args[$((j + 1))]:-}") && owner_from="-R"; break ;;
    -R*) owner=$(owner_of_repo_ref "${a#-R}") && owner_from="-R"; break ;;
    --repo=*) owner=$(owner_of_repo_ref "${a#--repo=}") && owner_from="-R"; break ;;
  esac
  j=$((j + 1))
done

if [ -z "$owner_from" ] && [ -n "${GH_REPO:-}" ]; then
  owner=$(owner_of_repo_ref "$GH_REPO") && owner_from="GH_REPO"
fi

# 引数の URL(pr view https://github.com/o/r/pull/1 など)。api のパスは下で見る。
if [ -z "$owner_from" ] && [ "$group" != api ]; then
  for a in "${pos[@]:2}"; do
    case "$a" in
      https://* | http://*)
        owner=$(owner_of_repo_ref "$a") && { owner_from="url"; break; } ;;
    esac
  done
fi

# repo view/clone/list/set-default の位置引数(OWNER/REPO。持ち主を省くとログイン中のユーザー)
if [ -z "$owner_from" ] && [ "$group" = repo ]; then
  case "$verb" in
    view | clone | set-default | sync)
      if [ -z "${pos[2]:-}" ]; then
        :    # 位置引数が無ければ remote
      elif [[ ${pos[2]} == */* ]]; then
        owner=$(owner_of_repo_ref "${pos[2]}") && owner_from="repo-arg"
      else
        owner=$GHTKN_OWNER; owner_from="repo-arg(self)"
      fi ;;
    list | ls) owner=${pos[2]:-$GHTKN_OWNER}; owner_from="repo-arg" ;;
  esac
fi

# api のパス:repos/OWNER/… なら OWNER、repos/{owner}/… は remote、ほかのパスは持ち主が決まらない
api_needs_remote=1
if [ -z "$owner_from" ] && [ "$group" = api ]; then
  ep=${pos[1]:-}
  ep=${ep#https://api.github.com}
  ep=${ep#/}
  case "$ep" in
    "repos/{owner}/"* | graphql) ;;
    repos/*/*)
      ep=${ep#repos/}; owner=${ep%%/*}; owner_from="api-path" ;;
    *) api_needs_remote=0 ;;
  esac
fi

# git の remote。gh と同じ選び方:gh repo set-default の値、なければ upstream・github・origin・最初の remote。
remote_owner() {
  local remotes r chosen="" resolved url
  remotes=$(git remote 2>/dev/null) || return 1
  [ -n "$remotes" ] || return 1
  for r in $remotes; do
    resolved=$(git config --get "remote.$r.gh-resolved" 2>/dev/null) || continue
    if [ "$resolved" = base ]; then
      chosen=$r; break
    elif [[ $resolved == */* ]]; then
      owner_of_repo_ref "$resolved"; return
    fi
  done
  if [ -z "$chosen" ]; then
    for r in upstream github origin; do
      if [[ $'\n'$remotes$'\n' == *$'\n'$r$'\n'* ]]; then chosen=$r; break; fi
    done
  fi
  [ -n "$chosen" ] || chosen=${remotes%%$'\n'*}
  url=$(git remote get-url "$chosen" 2>/dev/null) || return 1
  owner_of_repo_ref "$url"
}

if [ -z "$owner_from" ] && [ "$api_needs_remote" = 1 ]; then
  owner=$(remote_owner) && owner_from="remote"
fi

if [ -z "$owner_from" ]; then
  run_plain "owner=unknown"
fi
if [ "$owner" = "!" ]; then
  run_plain "host=not-github.com from=$owner_from"
fi
if [ "${owner,,}" != "${GHTKN_OWNER,,}" ]; then
  run_plain "owner=$owner from=$owner_from"
fi

# --- 5. ghtkn ---
case "$mode" in
  read) app=$GHTKN_APP_READ ;;
  write) app=$GHTKN_APP_WRITE ;;
  *) app=$GHTKN_APP_NONE ;;
esac
debug "route=ghtkn app=$app mode=$mode by=$mode_reason owner=$owner from=$owner_from"
exec "$GHTKN" exec -e "GH_TOKEN:$app" -- "$GH" "$@"
