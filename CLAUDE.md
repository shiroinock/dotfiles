# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Overview

nix-darwin + Home Manager による macOS (Apple Silicon) dotfiles管理リポジトリ。対象ホスト名は `MacBook-Air`、ユーザーは `shiroino`。

## Architecture

- **flake.nix** — エントリーポイント。nixpkgs-unstable / nix-darwin / home-manager を入力とし、`darwinConfigurations."MacBook-Air"` を定義
- **system.nix** — macOS システムレベル設定（Homebrew casks、PAM Touch ID、zsh有効化など）
- **home.nix** — Home Manager によるユーザー環境設定（パッケージ、zsh、git、starship、npm globalなど）
- **ghtkn.nix** — gh・git の認証を ghtkn に寄せる Home Manager のモジュール(home.nix が import)。gh の包みは `scripts/gh-ghtkn.sh`、git の helper は `scripts/ghtkn-git-credential.sh`、判定の試験は `checks.aarch64-darwin.gh-ghtkn`
- **terrier.nix** — terrier(資料の置き場の CLI)の launchd の設定(nix-darwin のモジュール)。受付箱の処理(ingest)と X の取り込み(x sync)だけ有効で、summarize と x.rescan は無効。ログのフォルダは switch の `extraActivation` で作る。`~/.config/terrier/` の設定は dotfiles で管理しない
- **config/** — アプリ固有の設定ファイル（starship.toml など）。home.nix の `xdg.configFile` で配置される

## Commands

```bash
# システム全体をビルド・適用（switch）
darwin-rebuild switch --flake .

# ビルドのみ（適用しない）
darwin-rebuild build --flake .

# flake.lock の更新
nix flake update
```

## Key Details

- nixpkgs チャネルは **unstable** を使用
- `nix.gc` が週に1度、14 日前に使っていた世代より古い世代と、どこからも使われていない store のパスを消す。`result` のリンクが無いビルドや `nix develop` の環境も消え、次に使うときに取り直す。開いたままの `nix develop` のシェルも守られないので、日をまたいで開いておくなら `nix develop --profile <パス>` で入る
- Spotlight の除外(`~/git`・`~/orca/workspaces`)は Nix で管理できないので、手で設定する。手順は `docs/spotlight.md`
- Homebrew は主に GUI アプリ (casks) 用。`onActivation.cleanup = "uninstall"` なので、switch のたびに system.nix に書いていない formula・cask は消える(`brew bundle --force-cleanup`)。手で `brew install` したものも残らないので、残したいものは `brews`・`casks` に足す
- zsh の `compinit` は Home Manager 側で `-u` 付きで実行し、system.nix 側では無効化している
- npm グローバルパッケージは `~/.npm-global` に配置（nix store が read-only のため）
- git の `core.hooksPath` は Home Manager で配る共通のフック(`scripts/git-hooks/`)。共通の処理のあと、各リポジトリの `hooks/<名前>` を呼ぶ(置くだけでふるまいが変わる `push-to-checkout`・`proc-receive` を除く)。共通の処理は2つ。pre-push では、push するコミットに `.github/workflows/pinact.yml` か `static-rules.yml` があれば shiroinock/workflows の共通の静的ルールを流し、チェックアウト中で変更がなければ直して push を止める(`SKIP_STATIC_RULES=1` で飛ばせる)。Git LFS を使うリポジトリ(`.gitattributes` に `filter=lfs`)では、git-lfs のフックを代わりに呼ぶ。`core.hooksPath` が読み取り専用の場所を向くので、`git lfs install` はフックを入れられず(フィルタの設定は Home Manager が入れている)、`pre-commit install` は断る。そうした道具を使うリポジトリでは、local の `core.hooksPath` を設定する(dotfiles 自身は `.githooks`)。そのときは共通のフックは動かず、そちらが優先される
- gh・git の GitHub の認証は ghtkn(GitHub App の短命のトークン、agent 方式)に寄せている(`ghtkn.nix`)。PATH の `gh` は包みで、読む操作は shiroinock/read、shiroinock への書く操作は shiroinock/write、決められないものと shiroinock 以外への書き込みは shiroinock/none の App で流す(断られる)。git は shiroinock のリポジトリだけ shiroinock/git。gh のログイン(OAuth)へは自動で落とさず、使うときは `gh-upstream` を明示する。ログインのたびに `ghtkn agent unlock --enable-refresh`。詳しくは `docs/ghtkn.md`
