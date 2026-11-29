# ghtkn:gh と git の GitHub の認証を、GitHub App の短命のユーザーのトークンに寄せる(持ち主が shiroinock のリポジトリだけ)。
# ほかの持ち主(App を入れられない stablyai/orca など)は、今の gh のログイン(OAuth)と gh auth git-credential のまま。
#
# App は4つ。並びの先頭が既定の App になるので、権限なしの none を先頭に置く(App を指定し忘れた ghtkn exec や、
# ghtkn の SDK を使う道具は none になり、何もできない)。
#   none  … 権限なし
#   read  … gh の読む操作(gh の包みが選ぶ)
#   git   … git の push・pull(git_owner で shiroinock のリポジトリの git がこれになる)
#   write … gh の書く操作(gh の包みが選ぶ)
# トークンは agent に置き、refresh を有効にする。agent は launchd で常駐させ、ログインのたびに
# `ghtkn-unlock`(= ghtkn agent unlock --enable-refresh)を1回流す。
{ pkgs, lib, config, ... }:
let
  owner = "shiroinock";

  # client_id は秘密ではない。null のものは、ユーザーが App を作って値をもらうまでの空き。
  # TODO: 4つの client_id を入れる(窓口経由でもらう)。
  clientIds = {
    none = null;
    read = null;
    git = null;
    write = null;
  };

  appName = role: "${owner}/${role}";
  appNames = lib.genAttrs [ "none" "read" "git" "write" ] appName;

  app = role: extra:
    { name = appName role; client_id = if clientIds.${role} == null then "TODO-${role}-client-id" else clientIds.${role}; }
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

  ghtkn-unlock = pkgs.writeShellApplication {
    name = "ghtkn-unlock";
    text = ''exec ${ghtkn} agent unlock --enable-refresh "$@"'';
  };
in
{
  home.packages = [ pkgs.ghtkn ghtkn-unlock gh ];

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

  # git:github.com の認証は gh auth git-credential(home.nix)。持ち主が shiroinock のリポジトリだけ ghtkn にする。
  # credential.<url> はパスの前方一致でも当たり、当たったものは設定の順に積み重なる(Home Manager は節の名前の順に書くので、
  # github.com の節のあとに github.com/shiroinock の節が来る)。空の helper で gh を外してから ghtkn を足す。
  # ghtkn は持ち主が git_owner に当たらないと既定の App(none)のトークンを返し、git はそこで止まって次の helper に進まないので、
  # ghtkn を github.com 全体には付けない。パスを helper に渡すため、github.com だけ useHttpPath を有効にする。
  # agent がロック中などで ghtkn が失敗したときは、gh(OAuth)に落とさず失敗させる(ghtkn-unlock を促すため)。
  programs.git.settings.credential = {
    "https://github.com".useHttpPath = true;
    "https://github.com/${owner}".helper = [ "" "!${ghtkn} git-credential" ];
  };
}
