# ghtkn で gh・git の認証をする

持ち主が shiroinock のリポジトリへの gh と git は、[ghtkn](https://github.com/suzuki-shunsuke/ghtkn)(nixpkgs の `pkgs.ghtkn`)が出す GitHub App の短命のユーザーのトークン(8 時間)で動く。ほかの持ち主(App を入れられない stablyai/orca など)は、これまでどおり gh のログイン(OAuth)と `gh auth git-credential` で動く。

設定は [`ghtkn.nix`](../ghtkn.nix)、gh の包みは [`scripts/gh-ghtkn.sh`](../scripts/gh-ghtkn.sh)、判定の試験は [`scripts/gh-ghtkn-test.sh`](../scripts/gh-ghtkn-test.sh)(`nix flake check` で流れる)。

## App

`~/.config/ghtkn/ghtkn.yaml` に、次の順で4つ並べる。先頭が既定の App なので、App を指定し忘れた `ghtkn exec` や、ghtkn の SDK を使う道具(aqua・pinact など)は none になり、何もできない。

| App | 使うところ | Repository permissions |
|---|---|---|
| `shiroinock/none` | 既定(指定し忘れ・決められない gh の操作) | なし |
| `shiroinock/read` | gh の読む操作 | Contents・Pull requests・Issues・Actions・Checks・Commit statuses・Metadata の Read |
| `shiroinock/git` | git の fetch・push(`git_owner: shiroinock`) | Contents・Workflows の Read and write、Metadata の Read |
| `shiroinock/write` | gh の書く操作 | Contents・Pull requests・Issues・Actions・Workflows の Read and write、Checks・Commit statuses・Metadata の Read |

- どの App も、Account permissions・Organization permissions は要らない。webhook は切ってよい。
- どの App も「Enable Device Flow」を有効にし、「Expire user authorization tokens」は有効のまま(切ると期限の無いトークンになる)。shiroinock のアカウントに、All repositories で入れる。
- read の Commit statuses は、`gh pr checks` がコミットの status も読むため。
- git の Workflows は、`.github/workflows/` を変えるコミットの push に要る(このリポジトリや Renovate のブランチなど、よくある)。
- write の Contents は、`gh pr merge`・`pr update-branch`・`release create`・`repo sync`・`issue develop`(ブランチを作る)と、`gh api` での ref の書き換えに要る。Actions の書き込みは `run rerun`・`run cancel`・`workflow run`・`cache delete` に、Workflows は workflow のファイルを変える PR の merge に要る。外すと、その操作だけが 403 になる。
- 秘密ではないので、client_id は `ghtkn.nix` の `clientIds` に書く。

## はじめに流すもの

1. 4つの App を作り(または直し)、client_id を `ghtkn.nix` の `clientIds` に入れる。
2. `darwin-rebuild switch --flake .` で入れる。launchd の user agent `org.nix-community.home.ghtkn-agent` が `ghtkn agent start` を常駐させる(ロックした状態で立ち上がる)。
3. `ghtkn-unlock` を流す(中身は `ghtkn agent unlock --enable-refresh`)。初めての回で passphrase を決める。
4. App ごとに一度だけ device flow を通す:`ghtkn auth shiroinock/none`、`ghtkn auth shiroinock/read`、`ghtkn auth shiroinock/git`、`ghtkn auth shiroinock/write`。refresh を有効にしているので、あとは期限が来ても agent が黙って更新する(使わないまま 7 日たった App は、もう一度 `ghtkn auth`)。
5. 確かめる(どれもトークンを出さない):
   - `ghtkn info`(agent が動いていて、版が揃っているか)
   - `ghtkn exec -e GH_TOKEN:shiroinock/read -- gh auth status`(トークンの頭が `ghu_` で隠れて出る)
   - `GH_GHTKN_DEBUG=1 gh pr list`(どの App を選んだかが1行出る)
   - `GIT_TRACE=1 git ls-remote https://github.com/shiroinock/<private のリポジトリ> 2>&1 >/dev/null | grep run_command`(`ghtkn git-credential get` が呼ばれる)

ログインのたび(と、`darwin-rebuild switch` で agent が立て直されたとき)に、`ghtkn-unlock` を1回流す。離席のときは `ghtkn agent lock` で閉じられる。

agent がロック中・止まっている・App のトークンが無いとき、shiroinock のリポジトリへの gh と git は失敗する(OAuth には落とさない)。エラーに `ghtkn` の名前が出たら、`ghtkn-unlock` か `ghtkn auth <app>` を流す。

## 戻し方

- その場だけ:gh は `GH_GHTKN=off gh …`。git は `GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=credential.https://github.com/shiroinock.helper GIT_CONFIG_VALUE_0='!gh auth git-credential' git push`(ghtkn が失敗したら gh に進む)。
- 全部:前の世代に戻す(`darwin-rebuild --rollback`)。または `home.nix` の `imports` から `./ghtkn.nix` を外して `darwin-rebuild switch`。agent が残っていれば `launchctl bootout gui/$(id -u)/org.nix-community.home.ghtkn-agent`。
- git だけ:`ghtkn.nix` の `"https://github.com/${owner}".helper` の行を消す(github.com 全体の `gh auth git-credential` に戻る)。gh だけ:`home.packages` の `gh` を `pkgs.gh` にする。

## git

```ini
[credential "https://github.com"]
	helper = ""
	helper = "!…/gh auth git-credential"
	useHttpPath = true
[credential "https://github.com/shiroinock"]
	helper = ""
	helper = "!…/ghtkn git-credential"
```

- `credential.<url>` はパスの前方一致でも当たり、当たった節はファイルの順に積み重なる。shiroinock の節で空の helper を置いて gh を外し、ghtkn だけにする。ghtkn は `git_owner` で shiroinock/git を選ぶ(パスを渡すため、github.com だけ `useHttpPath` を有効にする)。
- ghtkn を github.com 全体の helper にしないのは、持ち主が `git_owner` に当たらないと既定の App(none)のトークンを返すから。git は値を返した helper で止まって次に進まないので、stablyai/orca の push が none のトークンで断られる。
- 試した結果(`GIT_TRACE=1 git credential fill`、出力の資格情報は `/dev/null` に捨てた):
  - stablyai/orca:`gh auth git-credential get` だけが呼ばれる。
  - shiroinock/dotfiles:`ghtkn git-credential get` が app `shiroinock/git` で呼ばれ、agent が無いので失敗し、ほかの helper には進まない。
  - shiroinock の節に gh を後ろに足すと、ghtkn が失敗したあと `gh auth git-credential get` に進む(git は失敗した helper を飛ばして次を呼ぶ)。上の「その場だけ」の戻し方は、これを使う。
  - ghtkn に stablyai/orca のパスを直に渡すと、app `shiroinock/none` を選ぶ。

## gh の包み

PATH の `gh` は包み(`bin/gh` だけ。補完と man は元の gh)。中で呼ぶ gh と ghtkn は store の絶対パス。上から順に決める。

1. `GH_TOKEN`・`GITHUB_TOKEN` のどちらかが空でない(CI など)→ gh をそのまま。`GH_GHTKN=off` → gh をそのまま。`GH_HOST` が github.com でない → gh をそのまま。
2. `-h`・`--help`・`--version` → gh をそのまま。
3. 部分コマンドで読み書きを決める。
   - 読む:`pr view/list/checks/diff/status/checkout`、`issue view/list/status`、`run view/list/watch/download`、`workflow view/list`、`release view/list/download/verify`、`label list`、`cache list`、`repo view/clone/list/set-default`
   - 書く:`pr create/edit/merge/close/reopen/comment/review/ready/lock/unlock/update-branch/revert`、`issue create/edit/close/reopen/comment/delete/transfer/pin/unpin/lock/unlock/develop`、`run rerun/cancel/delete`、`workflow run/enable/disable`、`release create/edit/delete/delete-asset/upload`、`label create/edit/delete/clone`、`cache delete`、`repo sync`
   - `gh api`:`-X`/`--method` が GET・HEAD なら読む、POST・PUT・PATCH・DELETE なら書く。`-X` が無ければ、`-f`・`-F`・`--field`・`--raw-field`・`--input` のどれかがあれば書く(gh が POST にする)、無ければ読む。`graphql` は本文の `query=` の頭が `query`・`{` なら読む、`mutation` なら書く。
   - gh だけで済む・App の権限に無いもの(`auth`・`config`・`alias`・`extension`・`completion`・`browse`・`gist`・`codespace`・`project`・`org`・`ssh-key`・`gpg-key`・`secret`・`variable`・`search`・`status`・`attestation`・`ruleset`、`repo create/fork/edit/delete/rename/archive/unarchive/deploy-key/autolink/gitignore/license`)→ gh をそのまま。
   - それ以外(知らない部分コマンド・拡張・alias、`graphql` で本文が `-F query=@file` のように見えないもの、`-X` が知らないメソッド)→ none。
4. 対象の持ち主を、次の順で決める。
   1. `-R`・`--repo`(`-R x`・`-Rx`・`--repo=x`。`OWNER/REPO`・`HOST/OWNER/REPO`・URL)
   2. `GH_REPO`
   3. 位置引数の `https://github.com/OWNER/…`(`pr view <URL>` など)
   4. `repo view/clone/set-default/sync` の `OWNER/REPO`(持ち主を省くとログイン中のユーザー = shiroinock)、`repo list [OWNER]`
   5. `gh api` のパス:`repos/OWNER/…` なら OWNER。`repos/{owner}/…` と `graphql` は remote。ほかのパス(`user`・`notifications`・`search/…`・`orgs/…` など)は決まらない。
   6. git の remote(gh と同じ選び方:`gh repo set-default` の `remote.<名前>.gh-resolved`、無ければ upstream・github・origin・最初の remote)
   
   持ち主が shiroinock でない、決まらない、github.com でない → gh をそのまま(OAuth)。
5. `ghtkn exec -e GH_TOKEN:<shiroinock/read|write|none> -- gh "$@"`。引数はそのまま渡る。ghtkn が失敗すると gh は流れず、111 で終わる。

環境変数:

| 変数 | 効き目 |
|---|---|
| `GH_TOKEN`・`GITHUB_TOKEN` | 空でなければ、包みは何もしない |
| `GH_GHTKN=off` | 包みは何もしない |
| `GH_GHTKN=read\|write\|none` | App を決め打つ(持ち主の判定は残る。shiroinock でなければ OAuth のまま) |
| `GH_GHTKN_DEBUG=1` | 決めた経路を標準エラーに1行出す(トークンは出さない) |

### 迷った形

- 知らない部分コマンド・拡張・alias は none にした。拡張で書く操作をするなら `GH_GHTKN=write gh <拡張> …`。
- `gh api` の `graphql` の持ち主は remote で決める。query の中で別の持ち主のリポジトリを引くと、App のトークンが断られる(権限は広がらない)。
- `gh api` の repos 以外のパス(`user`・`user/installations`・`notifications`・`search/…`)は OAuth のまま。
- `secret`・`variable`・`ruleset`・`repo create/edit/fork/delete` などは、App に Secrets・Variables・Administration の権限を足していないので OAuth のまま。
- 位置引数を拾うとき、値を取るフラグの値を飛ばす。コマンドによって値を取らない短いフラグ(`pr view -w`、`pr merge -m`・`-r`・`-s` など)は飛ばさない。取り違えは「App のトークンが他人のリポジトリで断られる」か「OAuth のまま」のどちらかで、権限は広がらない。
- `pr checkout` は読む(API は read)。中の `git fetch` は git の credential helper(shiroinock/git)を使う。

### 任意のコマンドで包むときの要件(hunk-review 向けの控え)

gh の呼び出しを「任意のコマンドで包む」と、この包みはそのまま差し込める形になる:`<包み> gh <引数…>` が `ghtkn exec -e GH_TOKEN:<app> -- gh <引数…>` か `gh <引数…>` に置き換わる。包む側に要るのは次のこと。

- 包みは引数をそのまま(空白・引用符・空の引数を崩さず)最後のコマンドに渡し、終わりのコードと標準出力をそのまま返す(`ghtkn exec` は stdout に何も書かず、自分を gh に置き換える)。
- 判定には、引数・作業場所(git の remote)・環境変数(`GH_REPO`・`GH_HOST`・`GH_TOKEN`・`GITHUB_TOKEN`)が要る。包む側は作業場所と環境を変えずに呼ぶ。
- ghtkn が失敗したときは 111 で終わり、gh は流れない。包む側は 111 を「認証の用意が無い」として扱える。
