# garenne の self-hosted runner

非公開の shiroinock/garenne の CI のうち、aarch64-darwin の job をこの Mac で流す。GitHub の macOS の runner は Actions の無料枠を大きく使うため。設定は `github-runner.nix`。

## 守り

- 登録はリポジトリ単位で shiroinock/garenne だけ。ユーザー・org 単位にしない。公開リポジトリには付けない(フォークの PR が、この Mac でコードを走らせるため)。garenne を公開にするときは、先にこの runner を外す。
- garenne の Settings → Actions → General の「Fork pull request workflows (private repositories)」は切っておく。
- job は nix-darwin が作る専用のユーザー `_github-runner`(管理者でない)で走る。shiroino のホーム・鍵・1Password・ghtkn には触れない。
- garenne の workflow の job にも、非公開のリポジトリで、PR なら head が同じリポジトリのときだけ流す `if` を付けている(二重の守り。フォークの PR は workflow を書き換えられるので、頼りにはしない)。
- runner の自動更新は止めている。版は flake.lock の更新と switch でだけ上がる。GitHub は古くなった runner に job を回さなくなるので、lock を定期的に上げる。Idle なのに job が積まれたままなら、版の遅れを疑う。
- ephemeral にはしていない(毎回の登録に長く使うトークンが要るため)。作業場所は起動のたびに空にするが、job の間では残る。job は状態のディレクトリ(登録の情報を含む)を読み書きでき、書いたものはあとの job(main を含む)に残る。garenne の PR の作者は持ち主と、持ち主の Renovate・Claude だけという前提に立つ。
- job の nix は、この Mac の nix daemon と store を共有する。darwin では nix の sandbox が既定で切れているので、job のビルドは sandbox の外で nixbld のユーザーとして走る。

## 場所

| もの | 場所 |
|---|---|
| 状態(登録の情報) | `/var/lib/github-runners/garenne` |
| 作業場所(起動のたびに空にする) | `/var/lib/github-runners/_work/garenne` |
| ログ | `/var/log/github-runners/garenne` |
| 登録のトークン(登録のときだけ置く) | `/var/lib/github-runners/garenne.token` |

nix は、この Mac の nix daemon と store をそのまま使う。

## 登録する

登録には 1 時間で切れる登録トークンを使い、登録が済んだら消す。長く使う管理権のトークンは置かない。値は画面に出さない。

1. `sudo darwin-rebuild switch --flake ~/dotfiles`。`_github-runner` のユーザーと launchd のデーモン `org.nixos.github-runner-garenne` ができる。トークンが無い間は登録に失敗して終わり、5 分ごとに起動し直す(`KeepAlive`)。
2. 登録トークンを取って置く(リポジトリの管理権が要るので gh-upstream で):

   ```sh
   token=$(gh-upstream api -X POST repos/shiroinock/garenne/actions/runners/registration-token --jq .token) \
     && [ -n "$token" ] \
     && printf %s "$token" | sudo sh -c 'umask 077; f=/var/lib/github-runners/.garenne.token.new; cat > "$f" && chown _github-runner "$f" && mv "$f" /var/lib/github-runners/garenne.token || { rm -f "$f"; exit 1; }'
   unset token
   ```

   取れなかったときは何も書かない。`_github-runner` が読めるようにしてから置く。
3. `sudo launchctl kickstart system/org.nixos.github-runner-garenne` で起こす(`-k` は付けない。もう動いて登録している途中なら、そのままにする。待てば 5 分以内に自分でも起き直す)。
4. garenne の Settings → Actions → Runners で `garenne` が Idle になったら、すぐトークンを消す:`sudo rm /var/lib/github-runners/garenne.token`。トークンのファイルは job からも読めるので、消すまでは garenne に PR を push しない。

## 登録し直す

14 日つながらずに GitHub が runner を消したときなどは、次の順でやり直す。登録は、デーモンが起動したときに `.runner` が無いときだけ走る。

1. 止める:`sudo launchctl bootout system/org.nixos.github-runner-garenne`
2. `sudo rm /var/lib/github-runners/garenne/.runner`
3. 上の「登録する」の 2 でトークンを置く。
4. 戻す:`sudo launchctl bootstrap system /Library/LaunchDaemons/org.nixos.github-runner-garenne.plist`(switch では戻らない。plist が変わらないと load し直さないため)
5. `garenne` が Idle になったら、すぐトークンを消す。

`github-runner.nix` の `url`・`extraLabels` を変えたときも、switch のあとで同じように登録し直す(登録の情報が残っている間は、変えても反映されない)。属性名 `garenne` は runner の名前で、変えると状態・作業場所・ログのパスも変わる。

登録の間は、トークンが `config.sh` の引数として `ps` に見える(nix-darwin のモジュールの作り)。1 時間で切れるトークンで、登録が済めば消す。

ログは `/var/log/github-runners/garenne/launchd-stderr.log` を見る。直らない失敗のまま 5 分ごとに起き直し続けるのを止めるなら、上の 1 の `bootout` で止める。止まるのは次の再起動か、plist の変わる switch まで。ずっと止めるなら `github-runner.nix` で `enable = false` にして switch する。
