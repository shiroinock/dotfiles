# gh の包み。gh を、ghtkn の GitHub App の短命のトークンで流す。gh のログイン(OAuth)には落とさない
# (OAuth で流すのは、明示のコマンド gh-upstream だけ)。
# 前に GH・GHTKN・GHTKN_OWNER・GHTKN_APP_{NONE,READ,WRITE} を Nix が書き足す(gh-ghtkn.nix)。
#
# 決め方(上から順に):
#   1. GH_TOKEN・GITHUB_TOKEN のどちらかが空でない(CI など)、GH_GHTKN=off、
#      GH_HOST・-R などの向き先が github.com でない、手元だけで済む(auth・config・alias・extension …) → gh をそのまま
#   2. 部分コマンドから、読む / 書く / 決められない を決める
#   3. 読む                                  → read(持ち主を問わない。ほかの持ち主は公開のものだけ読める)
#      書く、かつ持ち主が GHTKN_OWNER         → write
#      書く、かつ持ち主がほか・決まらない     → none(断られる。gh-upstream を案内する)
#      決められない・App の権限に無い         → none(同じく案内する)
#   4. ghtkn exec -e GH_TOKEN:<app> -- gh …
# 持ち主は -R・GH_REPO・引数の URL・repo の位置引数・api のパス・git の remote の順に決める。
# GH_GHTKN=read|write|none で App を決め打ちできる。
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

# 1
# ghtkn exec で流した gh の子(shell の alias・拡張・pre-push の hook など)は GH_TOKEN を継ぐ。
# 包みが入れたトークンは印(GH_GHTKN_WRAPPED)で見分けて捨て、子の gh を分類し直す。
if [ "${GH_GHTKN_WRAPPED:-}" = 1 ]; then
  unset GH_TOKEN GITHUB_TOKEN GH_GHTKN_WRAPPED
fi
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
  # 短いフラグ -a・-f・-p は、コマンドによって値を取らない(pr review -a、pr checkout -f、release create -p)
  case "$1:${pos[0]:-}:${pos[1]:-}" in
    -a:pr:review | -a:cache:delete | -a:run:list | -a:run:ls | -a:workflow:list | -a:workflow:ls |-f:pr:checkout | -f:pr:co | -f:co:* | -f:pr:create | -f:pr:new | -f:label:create |-f:label:clone | -p:release:create | -p:release:new) return 1 ;;
  esac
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
    -s)
      # gh repo sync の -s は --source(値を取る)。ほかのコマンドの -s は値を取らない
      if [ "${pos[0]:-}" = repo ] && [ "${pos[1]:-}" = sync ]; then i=$((i + 1)); fi ;;
    -*)
      if takes_value "$a"; then i=$((i + 1)); fi ;;
    *) pos+=("$a") ;;
  esac
  i=$((i + 1))
done

# gh api --hostname <github.com 以外> には、github.com の App のトークンを渡さない
j=0
while [ "$j" -lt "${#args[@]}" ]; do
  a=${args[$j]}
  case "$a" in
    --) break ;;
    --hostname=*) h=${a#--hostname=} ;;
    --hostname) h=${args[$((j + 1))]:-}; j=$((j + 1)) ;;
    -*) if takes_value "$a"; then j=$((j + 1)); fi; j=$((j + 1)); continue ;;
    *) j=$((j + 1)); continue ;;
  esac
  if [ "${h,,}" != github.com ]; then
    run_plain "--hostname=$h"
  fi
  j=$((j + 1))
done

group=${pos[0]:-}
verb=${pos[1]:-}

# --- 3. 読み書き ---
# 出力:read・write・none(決められない)・plain(gh だけで済む・App の権限に無い)
classify_api() {
  local method="" has_body=0 has_input=0 has_opname=0 endpoint="" j=1 a v query=""
  # 位置引数は pos[1] が endpoint
  endpoint=${pos[1]:-}
  while [ "$j" -lt "${#args[@]}" ]; do
    a=${args[$j]}
    v=${args[$((j + 1))]:-}
    case "$a" in
      -X | --method) method=$v; j=$((j + 1)) ;;
      -X*) method=${a#-X} ;;
      --method=*) method=${a#--method=} ;;
      -f | -F | --field | --raw-field | -f* | -F* | --field=* | --raw-field=*)
        has_body=1
        case "$a" in
          -f | -F | --field | --raw-field) j=$((j + 1)) ;;
          --*) v=${a#*=} ;;
          *) v=${a:2} ;;
        esac
        [[ $v == query=* ]] && query=${v#query=}
        [[ $v == operationName=* ]] && has_opname=1 ;;
      --input | --input=*) has_body=1; has_input=1; [ "$a" = --input ] && j=$((j + 1)) ;;
      *) if takes_value "$a"; then j=$((j + 1)); fi ;;
    esac
    j=$((j + 1))
  done
  method=${method^^}
  endpoint=${endpoint#https://api.github.com}
  endpoint=${endpoint#/}
  if [ "$endpoint" = graphql ]; then
    # GraphQL はいつも POST。本文の query が1つの操作だけで、頭が query か { なら読む、mutation なら書く。
    # 中身が見えない(-F query=@…・--input)、operationName で選ぶ、mutation と query が混ざる形は決めない。
    query=${query#"${query%%[![:space:]]*}"}
    if [ "$has_input" = 1 ] || [ "$has_opname" = 1 ]; then
      echo none
      return
    fi
    case "$query" in
      mutation*) if [[ ${query#mutation} == *query* ]]; then echo none; else echo write; fi ;;
      query* | "{"*) if [[ $query == *mutation* ]]; then echo none; else echo read; fi ;;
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
    # 手元だけで済む(トークンを渡さない)
    "" | help | version | auth | config | alias | extension | ext | completion | preview | accessibility | \
      a11y | credits | __complete | __completeNoDesc)
      echo plain; return ;;
    # 持ち主を問わずに読む
    browse | search | status | attestation | at | co)
      echo read; return ;;
    # App に権限を載せていない(Secrets・Variables・Administration・Codespaces・Gists など)。gh-upstream で流す
    gist | codespace | cs | project | org | ssh-key | gpg-key | secret | variable | ruleset | rs | \
      copilot | agent-task)
      echo none; return ;;
  esac
  case "$group:$verb" in
    pr:view | pr:list | pr:ls | pr:checks | pr:diff | pr:status | pr:checkout | pr:co) echo read ;;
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
    repo:view | repo:clone | repo:list | repo:ls | repo:set-default | repo:gitignore | repo:license) echo read ;;
    # 引数も -R も無い repo sync は、手元のブランチを親から進めるだけ(GitHub へは書かない)
    repo:sync)
      if [ -n "${pos[2]:-}" ] || [[ " ${args[*]} " == *" -R"* || " ${args[*]} " == *" --repo"* ]]; then echo write; else echo read; fi ;;
    # 管理の権限(Administration)が要るもの、持ち主のリポジトリの外を作るものは App に載せない(none)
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
    https://* | http://* | ssh://* | git://*)
      # user@ と :port を剥がす
      rest=${r#*://}; host=${rest%%/*}; rest=${rest#*/}
      host=${host#*@}; host=${host%%:*} ;;
    *@*:*)
      host=${r#*@}; host=${host%%:*}; rest=${r#*:} ;;
    *:*)
      host=${r%%:*}; rest=${r#*:} ;;
    */*/*)
      host=${r%%/*}; rest=${r#*/} ;;
    */*)
      host=github.com; rest=$r ;;
    *)
      return 1 ;;
  esac
  host=${host,,}
  if [ "$host" != github.com ] && [ "$host" != www.github.com ] && [ "$host" != ssh.github.com ]; then
    echo "!"; return 0
  fi
  [ -n "${rest%%/*}" ] || return 1
  echo "${rest%%/*}"
}

# -R / --repo(gh と同じく最後のもの)。ほかのフラグの値(--body '-Rx' など)は飛ばす。
repo_ref=""
j=0
while [ "$j" -lt "${#args[@]}" ]; do
  a=${args[$j]}
  case "$a" in
    --) break ;;
    -R | --repo) repo_ref=${args[$((j + 1))]:-}; j=$((j + 1)) ;;
    -R*) repo_ref=${a#-R} ;;
    --repo=*) repo_ref=${a#--repo=} ;;
    --*=*) ;;
    -*) if takes_value "$a"; then j=$((j + 1)); fi ;;
  esac
  j=$((j + 1))
done
if [ -n "$repo_ref" ]; then
  owner=$(owner_of_repo_ref "$repo_ref") && owner_from="-R"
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
    "repos/:owner/"*) ;;
    repos/*/*)
      ep=${ep#repos/}; owner=${ep%%/*}; owner_from="api-path" ;;
    *) api_needs_remote=0 ;;
  esac
fi

# git の remote。gh と同じ選び方:github.com でない remote は除き、gh repo set-default の値、
# なければ upstream・github・origin・最初の remote。github.com の remote が1つも無ければ "!"(gh をそのまま)。
remote_owner() {
  local all r chosen="" resolved url o
  local -a gh_remotes=()
  local -A owner_by=()
  all=$(git remote 2>/dev/null) || return 1
  [ -n "$all" ] || return 1
  for r in $all; do
    url=$(git remote get-url "$r" 2>/dev/null) || continue
    o=$(owner_of_repo_ref "$url") || continue
    [ "$o" = "!" ] && continue
    gh_remotes+=("$r")
    owner_by[$r]=$o
  done
  if [ "${#gh_remotes[@]}" = 0 ]; then
    echo "!"; return 0
  fi
  for r in "${gh_remotes[@]}"; do
    resolved=$(git config --get "remote.$r.gh-resolved" 2>/dev/null) || continue
    if [ "$resolved" = base ]; then
      echo "${owner_by[$r]}"; return 0
    elif [[ $resolved == */* ]]; then
      owner_of_repo_ref "$resolved"; return
    fi
  done
  for chosen in upstream github origin; do
    if [ -n "${owner_by[$chosen]:-}" ]; then
      echo "${owner_by[$chosen]}"; return 0
    fi
  done
  echo "${owner_by[${gh_remotes[0]}]}"
}

# GH_REPO は、引数の URL・api のパスより弱い(gh もそう扱う)
if [ -z "$owner_from" ] && [ "$api_needs_remote" = 1 ] && [ -n "${GH_REPO:-}" ]; then
  owner=$(owner_of_repo_ref "$GH_REPO") && owner_from="GH_REPO"
fi

if [ -z "$owner_from" ] && [ "$api_needs_remote" = 1 ]; then
  owner=$(remote_owner) && owner_from="remote"
fi

# github.com の remote が無い checkout でも、remote に依らないコマンド(search・status・api graphql など)は流す
if [ "$owner" = "!" ] && [ "$owner_from" = remote ]; then
  case "$group" in
    search | status | attestation | at | api) owner=""; owner_from="" ;;
  esac
fi

if [ "$owner" = "!" ]; then
  run_plain "host=not-github.com from=$owner_from"
fi

# --- 5. App ---
hint=""
case "$mode:$mode_reason" in
  read:*) app=$GHTKN_APP_READ ;;
  write:GH_GHTKN) app=$GHTKN_APP_WRITE ;;
  write:*)
    if [ -n "$owner_from" ] && [ "${owner,,}" = "${GHTKN_OWNER,,}" ]; then
      app=$GHTKN_APP_WRITE
    else
      app=$GHTKN_APP_NONE
      hint="持ち主が ${owner:-決まらない}${owner_from:+($owner_from)}の書き込みは、gh のログイン(OAuth)に落とさない"
    fi ;;
  none:GH_GHTKN) app=$GHTKN_APP_NONE ;;
  *)
    app=$GHTKN_APP_NONE
    hint="gh $group${verb:+ $verb} は読み書きを決められない、または App に権限を載せていない" ;;
esac
debug "route=ghtkn app=$app mode=$mode by=$mode_reason owner=${owner:-?} from=${owner_from:-none}"
if [ -n "$hint" ]; then
  printf 'gh-ghtkn: %s ので、権限の無い App %s で流す(書き込みは断られる)。\n' "$hint" "$app" >&2
  printf 'gh-ghtkn: App を決め打つなら GH_GHTKN=read|write gh …、gh のログイン(OAuth)で流すなら gh-upstream' >&2
  printf ' %q' "${args[@]}" >&2
  printf '\n' >&2
fi
GH_GHTKN_WRAPPED=1 exec "$GHTKN" exec -e "GH_TOKEN:$app" -- "$GH" "${args[@]}"
