# ghtkn で gh・git の認証をする

gh と git の GitHub の認証は、[ghtkn](https://github.com/suzuki-shunsuke/ghtkn)(nixpkgs の `pkgs.ghtkn`)が出す GitHub App の短命のユーザーのトークン(8 時間)で動く。gh のログイン(OAuth)へは自動で落とさない。OAuth を使うのは、明示のコマンド `gh-upstream` だけ。

- 持ち主が shiroinock のリポジトリ:gh の読む操作は read、書く操作は write、git は git の App。
- ほかの持ち主:gh の読む操作は read の App(公開のものだけ読める)。書き込みは none の App に倒れて断られ、`gh-upstream` を案内する。git の fetch は公開なら認証なしで通り、push は断られる。

設定は [`ghtkn.nix`](../ghtkn.nix)、gh の包みは [`scripts/gh-ghtkn.sh`](../scripts/gh-ghtkn.sh)、git の helper は [`scripts/ghtkn-git-credential.sh`](../scripts/ghtkn-git-credential.sh)、判定の試験は `scripts/*-test.sh`(`nix flake check` で、偽の gh・ghtkn を使って流れる)。

## App

`~/.config/ghtkn/ghtkn.yaml` に、次の順で4つ並べる。先頭が既定の App なので、App を指定し忘れた `ghtkn exec` や、ghtkn の SDK を使う道具(aqua・pinact など)は none になり、何もできない。

| App | 使うところ | Repository permissions |
|---|---|---|
| `shiroinock/none` | 既定。決められない gh の操作、shiroinock 以外への書き込み | なし |
| `shiroinock/read` | gh の読む操作、subscope の launchd のジョブ | Contents・Pull requests・Issues・Actions・Checks・Commit statuses・Metadata の Read。Account permissions の Plan の Read |
| `shiroinock/git` | git の fetch・push(`git_owner: shiroinock`) | Contents・Workflows の Read and write、Metadata の Read |
| `shiroinock/write` | gh の書く操作(持ち主が shiroinock) | Contents・Pull requests・Issues・Actions の Read and write、Metadata の Read(Workflows・Checks・Commit statuses は付けていない。下の「write の実際の設定」) |

- Account permissions は read の Plan(Read)だけ。subscope が課金の明細(`GET /users/{user}/settings/billing/usage`)を読むのに要る([GitHub の文書](https://docs.github.com/en/rest/billing/usage)の「Get billing usage report for a user」。App のユーザーのトークンで使える)。ほかの App は Account permissions を持たない。Organization permissions はどの App も要らない。webhook は切ってよい。
- どの App も「Enable Device Flow」を有効にし、「Expire user authorization tokens」は有効のまま(切ると期限の無いトークンになる)。
- shiroinock のアカウントに入れる。git と write は **All repositories** で入れる(新しく作ったリポジトリやフォークに自動で入るように)。read も All repositories でよい。none は入れなくてもよい(入れても権限が無い)。
- read の Commit statuses は、`gh pr checks` がコミットの status も読むため。
- git の Workflows は、`.github/workflows/` を変えるコミットの push に要る(このリポジトリや Renovate のブランチなど、よくある)。
- write の Contents は、`gh pr merge`・`pr update-branch`・`release create`・`repo sync`・`issue develop`(ブランチを作る)と、`gh api` での ref の書き換えに要る。Actions の書き込みは `run rerun`・`run cancel`・`workflow run`・`cache delete` に、外すと、その操作だけが 403 になる(Actions を付ける前は、`run rerun` が「Resource not accessible by integration」で失敗した)。
- write の実際の設定(2027-01-02 に GitHub の App の画面で見た):Contents・Issues・Pull requests・Actions・Repository creation の Read and write と、Metadata の Read。
  - Workflows は付けていない。無くても、workflow のファイルを変える PR の `gh pr merge`(shiroinock/life-platform#42)と、workflow の変更が入った main を取り込む `gh pr update-branch`(shiroinock/garenne#320)は通った。`gh api` で workflow のファイルを直に書き換える操作は試していない(付けていないので、403 になる見込み)。付けないほうが、書く側のトークンでできることが1つ少ない。
  - Checks・Commit statuses の Read も付けていない。読む操作は read の App を使うので、困っていない。
  - Repository creation の Read and write が付いている。下の「リポジトリの作成は App に載せていない」という説明と合っていない。外すか、説明を変えるかは、まだ決めていない。
- client_id は秘密ではないので、`ghtkn.nix` の `clientIds` に書く。

## はじめに流すもの

1. 4つの App を作り(または直し)、client_id を `ghtkn.nix` の `clientIds` に入れる。
2. `darwin-rebuild switch --flake .` で入れる。launchd の user agent `org.nix-community.home.ghtkn-agent` が `ghtkn agent start` を常駐させる(ロックした状態で立ち上がる)。
3. `ghtkn agent unlock --enable-refresh` を流す。初めての回で passphrase を決める。
4. App ごとに一度だけ device flow を通す:`ghtkn auth shiroinock/none`、`ghtkn auth shiroinock/read`、`ghtkn auth shiroinock/git`、`ghtkn auth shiroinock/write`。refresh を有効にしているので、あとは期限が来ても agent が黙って更新する(使わないまま 7 日たった App は、もう一度 `ghtkn auth`)。
5. gh のログインを、ふだんの場所から `gh-upstream` の場所(`~/.config/gh-upstream`)へ移し、期限付きのトークンにし直す。順番を守る(キーチェーンの項目は、どちらの場所のログインでも同じ名前を使うため、先に消してから入れ直す)。
   1. `GH_GHTKN=off gh auth logout -h github.com`(ふだんの場所のログインを消す)
   2. `gh-upstream auth login --expiring -h github.com -p https`
   3. `gh-upstream auth status`(gh-upstream だけがログインしている)、`GH_GHTKN=off gh auth status`(ログインしていない)
   4. `gh-upstream auth login`(`gh auth login`)は、`-p https` のとき「Authenticate Git with your GitHub credentials?」と聞く。**No** と答える(Yes にすると `gh auth setup-git` が走り、`~/.gitconfig` に `[credential "https://github.com"]` と `[credential "https://gist.github.com"]` を書く。helper は空の `helper =` と `!<gh の絶対パス> auth git-credential`。これが `~/.config/git/config` の `ghtkn-git-credential` を上書きし、https の `git push` が `could not read Username` で止まる)。聞かれずに書かれる場合(`gh auth setup-git` を流したときなど)もあるので、ログインのあとに次を確かめる。
      - `git config --show-origin --get-all credential.https://github.com.helper`:`~/.config/git/config` の行(空の `helper =` と `ghtkn-git-credential` の2行)だけが出ればよい。`~/.gitconfig` の行(`gh auth git-credential`)が出たら、書かれている
      - 書かれていたら `git config --file ~/.gitconfig --remove-section 'credential.https://github.com'` と `git config --file ~/.gitconfig --remove-section 'credential.https://gist.github.com'` で消す(`--global` は `~/.gitconfig` が無いと、Nix store への symlink の `~/.config/git/config` を書き先にしてエラーになるので、`--file` で指す。節ごと消えるので、自分で足していた `username` などがあれば入れ直す。節が無いと非 0 で終わるが、害はない)
      - 消したら、上の `--get-all` をもう一度流して確かめる
6. 確かめる(どれもトークンを出さない):
   - `ghtkn info`(agent が動いていて、版が揃っているか)
   - `ghtkn exec -e GH_TOKEN:shiroinock/read -- gh auth status`(トークンの頭が `ghu_` で隠れて出る)
   - `GH_GHTKN_DEBUG=1 gh pr list`(どの App を選んだかが1行出る)
   - `GH_GHTKN_DEBUG=1 gh pr list -R stablyai/orca`(他人の公開リポジトリを read の App で読めるか。読めなければ報告する)
   - `GIT_TRACE=1 git ls-remote https://github.com/shiroinock/<private のリポジトリ> 2>&1 >/dev/null | grep run_command`(`ghtkn-git-credential get` が呼ばれる)
   - `gh-upstream auth login --expiring` が効いたか:`gh-upstream auth status` でトークンの頭(隠れて出る)が `ghu_` なら期限付き、`gho_` なら期限が無い。`gho_` のままなら報告する(OAuth のトークンは取り消すまで効く)
   - 課金の明細が read の App のトークンで読めるか:`ghtkn exec -e GH_TOKEN:shiroinock/read -- gh api "users/shiroinock/settings/billing/usage?year=$(date +%Y)&month=$(date +%-m)" --silent && echo ok`(中身は出さない)。あわせて `launchctl kickstart gui/$(id -u)/org.nix-community.home.subscope-github` のあと `~/Library/Logs/subscope-github.log` に失敗が出ていないか。読めなければ、下の「subscope を OAuth に戻す」

ログインのたび(と、`darwin-rebuild switch` で agent が立て直されたとき)に、`ghtkn agent unlock --enable-refresh` を1回流す。離席のときは `ghtkn agent lock` で閉じられる。

agent がロック中・止まっている・App のトークンが無いとき、gh と shiroinock のリポジトリへの git は失敗する(OAuth には落とさない)。エラーに `ghtkn` の名前が出たら、`ghtkn agent unlock --enable-refresh` か `ghtkn auth <app>` を流す。

## OAuth を明示して使う

| 場面 | コマンド |
|---|---|
| gh | `gh-upstream <gh の引数…>`(`GH_TOKEN`・`GITHUB_TOKEN` を外し、`GH_CONFIG_DIR=~/.config/gh-upstream` で gh を流す) |
| git の push(他人のリポジトリ) | `git -c credential.helper='!gh-upstream auth git-credential' push` |
| git の push・clone(shiroinock 以外の持ち主、gist.github.com の自分の gist) | helper が何も返さないので、端末では git が Username を聞く。PAT は打たず、上の `-c credential.helper='!gh-upstream auth git-credential'` を付けて流す(gist も同じ形で、URL は `https://gist.github.com/…`) |
| `gh pr checkout` した他人のフォークへの push | `GHTKN_GIT_APP=shiroinock/git git push`(フォークに shiroinock/git が入っていて、PR が「Allow edits by maintainers」のとき)。通らなければ上の OAuth の形 |

`repo-baseline`・`repo-new` は、もとから gh のログイン(OAuth)を明示して使う形にしてある(リポジトリの作成・Administration・シークレットは App に載せていない)。どちらも人が手で流すコマンドで、launchd のジョブではない。週に1度の見回り(全リポジトリへの repo-baseline)は shiroinock/workflows の GitHub Actions(`baseline.yml`、fine-grained のトークン `BASELINE_TOKEN`)で、この設定とは関係ない。

GitHub に触る launchd のジョブは subscope の `subscope-github` だけ(`subscope-quota` は gh を呼ばない)。読むだけ(`user`・`user/repos`・Actions の artifact・課金の明細)なので、`ghtkn exec -e GH_TOKEN:shiroinock/read -- subscope collect …` で read の App のトークンを渡す。subscope は自分の gh を持つので、PATH の包みは通らない。agent が閉じている間の回は失敗し、次の回(6 時間ごと)で埋まる。

### subscope を OAuth に戻す

read の App のトークンで課金の明細が読めない(`~/Library/Logs/subscope-github.log` に `github の課金を読めなかった` が出る)ときは、`home.nix` の `launchd.agents` の `subscopeGh` を `"upstream"` にして `darwin-rebuild switch --flake .`。`ghtkn exec` を外し、`GH_CONFIG_DIR=~/.config/gh-upstream` の gh のログイン(OAuth)で動く。課金の明細には OAuth の `user` スコープが要る(`gh-upstream auth refresh -h github.com -s user`)。

`watch-prs`・`merge-when-green` は包みの gh を使う(shiroinock の PR は read・write の App。他人の PR は読めても、merge は断られる)。

## 戻し方

- その場だけ:gh は `gh-upstream …`(OAuth)。git は上の `-c credential.helper=…` の形。
- 全部:前の世代に戻す(`darwin-rebuild --rollback`)。ログインは `gh-upstream` の場所にあるので、前の世代の gh で使うなら `gh-upstream auth logout` のあと `gh auth login`(ふだんの場所に入れ直す)。agent が残っていれば `launchctl bootout gui/$(id -u)/org.nix-community.home.ghtkn-agent`。
- git だけ:`ghtkn.nix` の `programs.git.settings.credential` の github.com の helper を `"!${lib.getExe pkgs.gh} auth git-credential"`(と `GH_CONFIG_DIR` の指定)に戻す。gh だけ:`home.packages` の `gh` を `pkgs.gh` にする。

## git

```ini
[credential "https://github.com"]
	helper = ""
	helper = "!…/ghtkn-git-credential"
	useHttpPath = true
[credential "https://gist.github.com"]
	helper = ""
```

- 空の helper で、Nix の git の system gitconfig の osxkeychain を外す。
- `ghtkn-git-credential` は、`get` のときだけ、パスの持ち主が shiroinock(大文字・小文字を問わない。ghtkn の `git_owner` の照合に合わせて小文字にそろえて渡す)か、`GHTKN_GIT_APP` があるときに `ghtkn git-credential` を呼ぶ。ほかは何も返さない。
- ghtkn を github.com 全体の helper に直に置かないのは、持ち主が `git_owner` に当たらないと既定の App(none)のトークンを返すから。git は値を返した helper で止まるので、明示の helper を後ろに足しても届かない。
- 試した結果(`GIT_TRACE=1 git credential fill`、資格情報の出力は `/dev/null` に捨てた。ghtkn の agent はまだ無い):
  - stablyai/orca:`ghtkn-git-credential get` が何も返さず、git は資格情報が無いまま止まる(`could not read Username`)。
  - shiroinock/dotfiles・ShiroiNock/dotfiles:`ghtkn git-credential` が app `shiroinock/git` で呼ばれ、agent が無いので失敗する。ほかの helper には進まない。
  - `-c credential.helper=…` を足すと、`ghtkn-git-credential` のあとにその helper が呼ばれる(OAuth を明示する形)。
  - `git ls-remote https://github.com/stablyai/orca.git`(公開):credential helper は呼ばれず、認証なしで通る。
  - ghtkn に stablyai/orca のパスを直に渡すと、app `shiroinock/none` を選ぶ。

## gh の包み

PATH の `gh` は包み(`bin/gh` だけ。補完と man は元の gh)。中で呼ぶ gh と ghtkn は store の絶対パス。上から順に決める。

1. gh をそのまま流す(トークンを渡さない)もの:
   - `GH_TOKEN`・`GITHUB_TOKEN` のどちらかが空でない(CI など)、`GH_GHTKN=off`
   - `GH_HOST`・`-R`・remote の向き先が github.com でない(remote は github.com のものだけを見る。1つも無ければこれ)
   - `-h`・`--help`・`--version`、手元だけで済む部分コマンド(`auth`・`config`・`alias`・`extension`・`completion`・`preview` など)。ふだんの場所にはログインが無いので、OAuth のトークンには届かない
2. 部分コマンドで、読む・書く・決められないを決める。
   - 読む:`pr view/list/checks/diff/status/checkout`、`issue view/list/status`、`run view/list/watch/download`、`workflow view/list`、`release view/list/download/verify`、`label list`、`cache list`、`repo view/clone/list/set-default/gitignore/license`、`browse`・`search`・`status`・`attestation`
   - 書く:`pr create/edit/merge/close/reopen/comment/review/ready/lock/unlock/update-branch/revert`、`issue create/edit/close/reopen/comment/delete/transfer/pin/unpin/lock/unlock/develop`、`run rerun/cancel/delete`、`workflow run/enable/disable`、`release create/edit/delete/delete-asset/upload`、`label create/edit/delete/clone`、`cache delete`、`repo sync`
   - `gh api`:`-X`/`--method` が GET・HEAD なら読む、POST・PUT・PATCH・DELETE なら書く。`-X` が無ければ、`-f`・`-F`・`--field`・`--raw-field`・`--input` のどれかがあれば書く(gh が POST にする)、無ければ読む。`graphql` は、本文の `query=` が1つの操作だけで、頭が `query`・`{` なら読む、`mutation` なら書く。
   - 決められない(→ none):知らない部分コマンド・拡張・alias、`graphql` で本文が見えない(`-F query=@file`・`--input`)・`operationName` で選ぶ・`query` と `mutation` が混ざる形、`-X` が知らないメソッド
   - App に権限を載せていない(→ none):`gist`・`codespace`・`project`・`org`・`ssh-key`・`gpg-key`・`secret`・`variable`・`ruleset`・`copilot`・`agent-task`、`repo create/fork/edit/delete/rename/archive/unarchive/deploy-key/autolink`
3. App を決める。
   - 読む → read(持ち主を問わない)
   - 書く、かつ持ち主が shiroinock → write
   - 書く、かつ持ち主がほか・決まらない → none
   - 決められない・権限を載せていない → none
   
   none のときは、標準エラーに理由と「`GH_GHTKN=read|write gh …` か `gh-upstream <元の引数>`」の案内を出す。
4. `ghtkn exec -e GH_TOKEN:<app> -- gh "$@"`。引数はそのまま渡る。ghtkn が失敗すると gh は流れず、111 で終わる。

持ち主は、次の順で決める(gh が対象を決める順に合わせた)。

1. `-R`・`--repo`(`-R x`・`-Rx`・`--repo=x`。いくつもあれば最後のもの。ほかのフラグの値、たとえば `--body '-Rx'` は飛ばす)
2. 位置引数の `https://github.com/OWNER/…`(`pr view <URL>` など)
3. `repo view/clone/set-default/sync` の `OWNER/REPO`(持ち主を省くとログイン中のユーザー = shiroinock)、`repo list [OWNER]`
4. `gh api` のパス:`repos/OWNER/…` なら OWNER。`repos/{owner}/…`・`repos/:owner/…`・`graphql` は下の 5・6。ほかのパス(`user`・`notifications`・`search/…` など)は決まらない。
5. `GH_REPO`
6. git の remote(gh と同じ選び方:github.com の remote だけを見て、`gh repo set-default` の `remote.<名前>.gh-resolved`、無ければ upstream・github・origin・最初の remote)

環境変数:

| 変数 | 効き目 |
|---|---|
| `GH_TOKEN`・`GITHUB_TOKEN` | 空でなければ、包みは何もしない |
| `GH_GHTKN=off` | 包みは何もしない(gh はログインしていないので、認証なしで流れる) |
| `GH_GHTKN=read\|write\|none` | App を決め打つ(持ち主を問わない。明示なので、他人のリポジトリへの write も渡す) |
| `GH_GHTKN_DEBUG=1` | 決めた経路を標準エラーに1行出す(トークンは出さない) |
| `GH_REPO`・`GH_HOST` | gh と同じく対象を決める(上の順) |

### 迷った形

- 知らない部分コマンド・拡張・alias は none にした。拡張で書く操作をするなら `GH_GHTKN=write gh <拡張> …`。
- `gh api` の `graphql` の持ち主は remote で決める。読む query は read なので持ち主によらない。mutation の対象が別の持ち主でも remote が shiroinock なら write を渡す(App が入っていないので断られる。権限は広がらない)。
- `gh api` の repos 以外のパス(`user`・`user/installations`・`notifications`・`search/…`)は、GET なら read、書き込みなら持ち主が決まらないので none。
- `status`(通知を読む)・`search` は read にした。App のトークンで通知が読めなければ、`gh-upstream status`。
- 他人の公開リポジトリの読み取りを read の App で通す。App の入っていないリポジトリでは read と none は同じふるまい(公開のものだけ読める)なので、read が断られる形なら none でも同じく断られる。まだ実際のトークンでは確かめていない(はじめに流すものの 6)。
- 位置引数を拾うとき、値を取るフラグの値を飛ばす。コマンドによって値を取らない短いフラグ(`pr view -w`、`pr merge -m`・`-r`・`-s` など)は飛ばさない。取り違えても、渡すのは read か、shiroinock の write か、none で、OAuth には落ちない。

### 任意のコマンドで包むときの要件(hunk-review 向けの控え)

gh の呼び出しを「任意のコマンドで包む」と、この包みはそのまま差し込める形になる:`<包み> gh <引数…>` が `ghtkn exec -e GH_TOKEN:<app> -- gh <引数…>` か `gh <引数…>` に置き換わる。包む側に要るのは次のこと。

- 包みは引数をそのまま(空白・引用符・空の引数を崩さず)最後のコマンドに渡し、終わりのコードと標準出力をそのまま返す(`ghtkn exec` は stdout に何も書かず、自分を gh に置き換える)。案内は標準エラーにだけ出す。
- 判定には、引数・作業場所(git の remote)・環境変数(`GH_REPO`・`GH_HOST`・`GH_TOKEN`・`GITHUB_TOKEN`)が要る。包む側は作業場所と環境を変えずに呼ぶ。
- ghtkn が失敗したときは 111 で終わり、gh は流れない。包む側は 111 を「認証の用意が無い」として扱える。
- OAuth が要る呼び出しは、包む側が `gh-upstream` を明示して呼ぶ(包みは OAuth に落とさない)。

#### 実際の設定

`ghtkn.nix` が、`gh-route`(`scripts/gh-route.nix`)を入れ、hunk-review の設定を Home Manager で置く(`$XDG_CONFIG_HOME/hunk-review/config.toml`)。ほかの節は書かず、既定のままにする。

```toml
[gh]
wrapper = ["/nix/store/…-gh-route/bin/gh-route"]
```

hunk-review は gh を絶対パスに解決し、`wrapper + [<gh の絶対パス>, 引数…]` で起こす。private リポジトリの `git fetch` も `wrapper + [<git の絶対パス>, …]` で流れる(`[git] fetch_auth = "auto"`)。`gh-route` は先頭の basename で振り分ける。

- gh:先頭を外し、上の要件のとおり引数・作業場所・環境・標準入力・終わりのコードをそのまま、dotfiles の gh の包みに `exec` で渡す(読む・書くと持ち主で App が決まる)。hunk-review のスレッドの resolve は `-R` なしの graphql の mutation で、空の作業場所から流れて持ち主が決まらないので、`query=mutation…` を含む `gh api` だけ `GH_GHTKN=write` にする(`GH_GHTKN` を自分で指定していればそれを尊重する)。mutation の引数はスレッドの ID だけで持ち主が分からないので、shiroinock 以外の PR のスレッドでも write の App で流れる。write の App は shiroinock にしか入っていないので、他人のリポジトリでは GitHub に断られる(権限は広がらない)
- git:`GH_TOKEN`・`GITHUB_TOKEN` が無ければ `ghtkn exec -e GH_TOKEN:shiroinock/read -- git …` で流す。fetch の credential helper(`gh auth git-credential`)がそのトークンを使う。read の App が入っていない持ち主の private リポジトリは fetch できない
- それ以外の先頭は、使い方を標準エラーに出して 2 で終わる

試験は `checks.aarch64-darwin.gh-ghtkn`(偽の gh・git・ghtkn で、絶対パスの gh、read・write の振り分け、graphql の mutation、git fetch、標準入力・引数・終わりのコードの素通しを確かめる)。

すでに手で置いた `config.toml` があると、Home Manager は上書きせず switch が止まる。そのときは中身を `[gh] wrapper` へ移して手のファイルを消す。
