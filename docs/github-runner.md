# garenne の self-hosted runner

非公開の shiroinock/garenne の CI のうち、aarch64-darwin の job をこの Mac で流す。GitHub の macOS の runner は Actions の無料枠を大きく使うため。設定は `github-runner.nix`。

## 守り

- 登録はリポジトリ単位で shiroinock/garenne だけ。ユーザー・org 単位にしない。公開リポジトリには付けない(フォークの PR が、この Mac でコードを走らせるため)。garenne を公開にするときは、先にこの runner を外す。
- garenne の Settings → Actions → General の「Fork pull request workflows (private repositories)」は切っておく。
- job は nix-darwin が作る専用のユーザー `_github-runner`(管理者でない)で走る。shiroino のホーム・鍵・1Password・ghtkn には触れない。
- garenne の workflow の job にも、非公開のリポジトリで、PR なら head が同じリポジトリのときだけ流す `if` を付けている(二重の守り。フォークの PR は workflow を書き換えられるので、頼りにはしない)。
- runner の自動更新は止めている(nixpkgs の github-runner の版で上がる)。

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

1. `sudo darwin-rebuild switch --flake ~/dotfiles`。`_github-runner` のユーザーと launchd のデーモン `org.nixos.github-runner-garenne` ができる。トークンが無い間は、デーモンが 30 秒ごとに起動し直す。
2. 登録トークンを取って置く(リポジトリの管理権が要るので gh-upstream で):

   ```sh
   gh-upstream api -X POST repos/shiroinock/garenne/actions/runners/registration-token --jq .token \
     | sudo sh -c 'umask 077; cat > /var/lib/github-runners/garenne.token && chown _github-runner /var/lib/github-runners/garenne.token'
   ```

   ファイルができると、デーモンが登録して動き出す。
3. garenne の Settings → Actions → Runners で `garenne` が Idle になったら、トークンを消す:`sudo rm /var/lib/github-runners/garenne.token`

## 登録し直す

14 日つながらずに GitHub が runner を消したときなどは、登録の情報を消してから、上の 2・3 をやり直す。

```sh
sudo rm /var/lib/github-runners/garenne/.runner
```

ログは `/var/log/github-runners/garenne/launchd-stderr.log` を見る。
