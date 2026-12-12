# azooKey への切り替え

日本語入力を Google 日本語入力から [azooKey](https://github.com/azooKey/azooKey-Desktop) に切り替える手順。入力ソースの操作は画面から手で行う。

## いまの状態(2026-12-13 に確認)

- azooKey は `system.nix` の Homebrew の cask `azookey` で入れている。cask は Homebrew 公式のもので、GitHub の azooKey/azooKey-Desktop の release にある pkg を入れる。手元の版は 0.1.4、cask の版は 0.1.5。nixpkgs には無い。
- Google 日本語入力は dotfiles の外で、手で pkg を入れたもの。`system.nix` に書いていないが、Homebrew で入れていないので `onActivation.cleanup = "uninstall"` では消えない。
- 有効な第三者の入力ソース(`com.apple.inputsources` の `AppleEnabledThirdPartyInputSources`)には Google 日本語入力だけがあり、azooKey は無い。

## 切り替える手順

1. 版を上げる場合は `brew upgrade --cask azookey` を流す(pkg なので管理者のパスワードを聞かれることがある)。`darwin-rebuild switch` では上がらない。
2. 「システム設定」>「キーボード」>「テキスト入力」の「入力ソース」の「編集…」を開く。
3. 「+」から「日本語」の azooKey を追加する。
4. 一覧から Google 日本語入力の項目を削除する。
5. azooKey が「+」の一覧に出ない、または切り替えられないときは、ログアウトしてログインし直し、2 からやり直す。

入力ソースから外すだけで、Google 日本語入力の本体とデータは残る。戻すときは同じ画面で Google 日本語入力を追加し直す。

## ユーザー辞書

Google 日本語入力のユーザー辞書のファイル(`~/Library/Application Support/Google/JapaneseInput/user_dictionary.db`)は無いので、移す単語は無い。入力の学習履歴を移す手順は、ここでは扱わない。

## あとで決めること

`home.nix` の activation で流す `config/macos/configure-input-sources.py` は、azooKey を `com.apple.HIToolbox` にだけ書いていて、上の第三者の入力ソースの一覧には書かない。そのため、このスクリプトだけでは azooKey が有効になっていないとみられる。スクリプトを直すか外すかは、あとで決める。
