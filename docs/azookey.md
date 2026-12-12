# azooKey への切り替え

日本語入力を Google 日本語入力から [azooKey](https://github.com/azooKey/azooKey-Desktop) に切り替える手順。

## 入れ方

- azooKey は `system.nix` の Homebrew の cask `azookey` で入れる。cask は Homebrew 公式のもので、GitHub の azooKey/azooKey-Desktop の release にある pkg を入れる。nixpkgs には無い(2026-12-13 に確認)。
- 有効な入力ソースへの追加は、`home.nix` の activation で流す `config/macos/configure-input-sources.py` が行う(`com.apple.inputsources` の `AppleEnabledThirdPartyInputSources` に azooKey の日本語を足す)。ほかの入力ソースは消さない。
- Google 日本語入力は dotfiles の外で、手で pkg を入れたもの。Homebrew で入れていないので、`onActivation.cleanup = "uninstall"` では消えない。

## 適用したあとに確かめる

1. `sudo darwin-rebuild switch --flake .` を流す。
2. メニューバーの入力メニューか、「システム設定」>「キーボード」>「テキスト入力」の「入力ソース」の「編集…」に azooKey があるかを見る。
3. 無いときは、ログアウトしてログインし直し、もう一度見る。
4. それでも無いときは、同じ画面の「+」>「日本語」から azooKey を手で追加する。
5. azooKey を選んで、日本語を入力・変換できることを確かめる。
6. 英数・かな(Kanata では左右のコマンドの単独押し)で英字と日本語が切り替わり、メニューバーの表示も変わることを確かめる。切り替わらないときは、4 の画面で「+」から azooKey の英字も追加する。

## Google 日本語入力を外す

azooKey で入力できることを確かめてから行う。

1. 「システム設定」>「キーボード」>「テキスト入力」の「入力ソース」の「編集…」で、Google 日本語入力の項目を「−」で削除する。
2. ログアウトしてログインし直し、azooKey で入力できることを確かめる。
3. アプリも削除する場合は、Finder の「アプリケーション」>「GoogleJapaneseInput」フォルダの `UninstallGoogleJapaneseInput` を開く(管理者のパスワードを聞かれる)。

1 だけなら本体は残り、同じ画面から追加し直せば戻せる。3 でユーザーのデータ(`~/Library/Application Support/Google/JapaneseInput`)が残るかは確かめていない。

## ユーザー辞書

Google 日本語入力にユーザー辞書の単語がある場合は、アンインストールの前に、辞書ツールでテキストに書き出しておく。2026-12-13 の時点では、ユーザー辞書のファイル(`user_dictionary.db`)が無く、移す単語は無かった。入力の学習履歴を移す手順は、ここでは扱わない。

## 版を上げる

`darwin-rebuild switch` は cask を上げない。上げるときは手で流す(pkg なので管理者のパスワードを聞かれることがある)。

```bash
brew upgrade --cask azookey
```
