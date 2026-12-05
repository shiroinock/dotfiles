# ghtkn:gh と git の GitHub の認証を、GitHub App の短命のユーザーのトークンに寄せる。
# gh のログイン(OAuth)へは自動で落とさない。OAuth を使うのは、明示のコマンド gh-upstream だけ
# (GH_CONFIG_DIR を ~/.config/gh-upstream に分けたログイン。ふだんの gh の設定の場所には OAuth のトークンを置かない)。
#
# App は4つ。並びの先頭が既定の App になるので、権限なしの none を先頭に置く(App を指定し忘れた ghtkn exec や、
# ghtkn の SDK を使う道具は none になり、何もできない)。
#   none  … 権限なし(決められない gh の操作、shiroinock 以外への書き込み)
#   read  … gh の読む操作(持ち主を問わない。ほかの持ち主は公開のものだけ読める)と、subscope の launchd のジョブ
#   git   … git の push・pull(git_owner で shiroinock のリポジトリの git がこれになる)
#   write … gh の書く操作(持ち主が shiroinock のとき)
# トークンは agent に置き、refresh を有効にする。agent は launchd で常駐させ、ログインのたびに
# `ghtkn agent unlock --enable-refresh` を1回流す。
{ pkgs, lib, config, ... }:
let
  owner = "shiroinock";

  # client_id は秘密ではない。
  clientIds = {
    none = "Iv23liFSozYf316fQ3n2";
    read = "Iv23liPDnx6rEcM7CAgw";
    git = "Iv23licpnlqGbDlZgcZY";
    write = "Iv23liH8EUK2iEbet0Jn";
  };

  appName = role: "${owner}/${role}";
  appNames = lib.genAttrs [ "none" "read" "git" "write" ] appName;

  app = role: extra:
    { name = appName role; client_id = clientIds.${role}; }
    // extra;

  ghtknConfig = {
    backend.type = "agent";
    apps = [
      (app "none" { })
      (app "read" { })
      (app "git" { git_owner = owner; })
      (app "write" { })
    ];
  };

  ghtkn = lib.getExe pkgs.ghtkn;

  # gh の包み。bin/gh だけ包みにして、補完や man は元の gh のものを使う。
  gh-ghtkn = pkgs.callPackage ./scripts/gh-ghtkn.nix {
    inherit owner;
    apps = { inherit (appNames) none read write; };
  };
  gh = pkgs.symlinkJoin {
    name = "gh-ghtkn-${pkgs.gh.version}";
    paths = [ gh-ghtkn pkgs.gh ];
    meta.mainProgram = "gh";
  };

  # hunk-review の [gh] wrapper に置くコマンド。`gh-route gh <引数…>` の gh を外して、包みの gh に引数をそのまま渡す
  gh-route = pkgs.callPackage ./scripts/gh-route.nix { ghBin = "${gh}/bin/gh"; ghtknBin = ghtkn; readApp = appNames.read; };

  # gh のログイン(OAuth)で gh を流す、明示のコマンド。ふだんの gh とは設定の場所を分ける。
  ghUpstreamConfigDir = "${config.xdg.configHome}/gh-upstream";
  gh-upstream = pkgs.writeShellApplication {
    name = "gh-upstream";
    text = ''
      unset GH_TOKEN GITHUB_TOKEN
      # 拡張や shell alias の中の gh が包みに戻って App のトークンになるのを防ぐ
      export GH_GHTKN=off
      export GH_CONFIG_DIR=${lib.escapeShellArg ghUpstreamConfigDir}
      exec ${lib.getExe pkgs.gh} "$@"
    '';
  };

  # git の credential helper。持ち主が shiroinock(か GHTKN_GIT_APP があるとき)だけ ghtkn に渡す
  ghtkn-git-credential = pkgs.callPackage ./scripts/ghtkn-git-credential.nix { inherit owner; };
in
{
  # home.nix の自作スクリプト(watch-prs など)が、包みの gh と gh-upstream の設定の場所を使う。
  # subscope の launchd のジョブ(home.nix)は、ghtkn と read の App の名前を使う
  _module.args.ghtknShared = { inherit gh ghUpstreamConfigDir ghtkn appNames; };

  home.packages = [ pkgs.ghtkn gh gh-upstream gh-route ];

  # hunk-review は素の gh を起こすので、gh の呼び出しを gh-route で包む(wrapper + ["gh", 引数…])。ほかの節は既定のまま
  xdg.configFile."hunk-review/config.toml".text = ''
    [gh]
    wrapper = [${builtins.toJSON (lib.getExe gh-route)}]
  '';

  xdg.configFile."ghtkn/ghtkn.yaml".source =
    (pkgs.formats.yaml { }).generate "ghtkn.yaml" ghtknConfig;

  # agent はロックした状態で立ち上がる。`ghtkn agent stop` は成功で終わるので、失敗で落ちたときだけ立て直す。
  # ソケットは ~/.cache/ghtkn/agent.sock(XDG_RUNTIME_DIR・XDG_CACHE_HOME が無いときの既定。クライアントも同じ所を見る)。
  launchd.agents.ghtkn-agent = {
    enable = true;
    config = {
      ProgramArguments = [ ghtkn "agent" "start" ];
      RunAtLoad = true;
      KeepAlive.SuccessfulExit = false;
      ProcessType = "Interactive";
      StandardOutPath = "${config.home.homeDirectory}/Library/Logs/ghtkn-agent.log";
      StandardErrorPath = "${config.home.homeDirectory}/Library/Logs/ghtkn-agent.log";
    };
  };

  # git:Nix の git の system gitconfig は credential.helper に osxkeychain を入れているので、darwin-rebuild で git の
  # store のパスが替わるたびにキーチェーンが見知らぬプログラム扱いしてパスワードを聞いてくる。helper は system → global の
  # 順に積み重なるため、空の値で osxkeychain を外してから足す。github.com は ghtkn-git-credential だけ(持ち主のパスを
  # 渡すため useHttpPath を有効にする)、gist.github.com は何も足さない(公開の gist の clone は認証なしで通る)。
  # gh のログイン(OAuth)で push するときは明示する:git -c credential.helper='!gh-upstream auth git-credential' push
  programs.git.settings.credential = {
    "https://github.com" = {
      helper = [ "" "!${lib.getExe ghtkn-git-credential}" ];
      useHttpPath = true;
    };
    "https://gist.github.com".helper = [ "" ];
  };
}
