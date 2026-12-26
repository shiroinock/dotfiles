# Spotlight の除外

リポジトリや worktree を Spotlight の索引から外す手順。ファイルが多く、書き換えも多いので、索引を作り続ける負荷を減らす。

Nix では管理していないので、Mac を移行したときや macOS を入れ直したときは手で設定する。

## 設定する

1. 「システム設定」>「Spotlight」>「検索のプライバシー…」を開く。
2. 「+」で次の2つを追加する。
   - `~/git`
   - `~/orca/workspaces`

中に新しく作るリポジトリや worktree も除外されるので、足し直さなくてよい。

除外した場所は、`mdfind` や、Spotlight の索引を使うアプリの検索にも出なくなる。

## 効いているかを確かめる

```bash
for d in ~/git ~/orca/workspaces ~; do
  echo "$d $(mdfind -onlyin "$d" "kMDItemFSName == 'README.md'" | wc -l)"
done
```

上の2つが 0 で、`~` が 0 でなければ効いている。`~` も 0 なら、除外ではなく索引そのものが止まっている(`mdutil -s /` で見る)。

## Nix で管理しない理由

2026-12-26 に macOS 26.6.2 で調べた。

- nix-darwin に、Spotlight の除外の項目が無い。
- フォルダに `.metadata_never_index` を置いても除外されない(試して、中のファイルが検索に出た)。
- フォルダ名の末尾を `.noindex` にすると除外されるが、`~/git` などの名前を変えると、worktree や各ツールが覚えている絶対パスが壊れる。
- 除外の一覧は `/System/Volumes/Data/.Spotlight-V100/VolumeConfiguration.plist` にあるとされるが、書き換えは Apple が公開している方法ではない。macOS の更新で黙って効かなくなるおそれがあるので、activation では触らない(試していない)。
