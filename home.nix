{ pkgs, subscopePkg, terrierPkg, lib, config, ghtknShared, ... }:
let
  codexFontFamily = "PlemolJP Console NF";

  # 自分の GitHub リポジトリに共通の設定(ワークフロー・シークレット・main の保護など)を入れるコマンドと、
  # リポジトリを作って同じ設定を入れるコマンド。中身は shiroinock/workflows にあり、テンプレートと同じ版を
  # その場で取ってきて動かす(nix が PATH にあること)。どちらも人が手で流すコマンド(launchd のジョブではない)。
  # リポジトリの管理(作成・シークレット・ルールセット)は App に載せていないので、gh のログイン(OAuth、gh-upstream の設定の場所)で流す。
  ghUpstreamEnv = ''
    unset GH_TOKEN GITHUB_TOKEN
    export GH_GHTKN=off GH_CONFIG_DIR=${lib.escapeShellArg ghtknShared.ghUpstreamConfigDir}
  '';
  repo-baseline = pkgs.writeShellScriptBin "repo-baseline" ''
    ${ghUpstreamEnv}
    exec nix run github:shiroinock/workflows#repo-baseline -- "$@"
  '';
  repo-new = pkgs.writeShellScriptBin "repo-new" ''
    ${ghUpstreamEnv}
    exec nix run github:shiroinock/workflows#repo-new -- "$@"
  '';

  # PR の検査が落ち着くまで見張り、結果を1行ずつ出すスクリプト
  watch-prs = pkgs.writeShellApplication {
    name = "watch-prs";
    runtimeInputs = [ ghtknShared.gh pkgs.jq pkgs.coreutils ];
    text = builtins.readFile ./scripts/watch-prs.sh;
  };

  # watch-prs で緑になった PR をマージコミットでマージするスクリプト
  merge-when-green = pkgs.writeShellApplication {
    name = "merge-when-green";
    runtimeInputs = [ ghtknShared.gh watch-prs ];
    text = builtins.readFile ./scripts/merge-when-green.sh;
  };

  # push の前に、shiroinock/workflows の共通の静的ルールを流して直す(pinact.yml か static-rules.yml のあるリポジトリだけ)
  static-rules-pre-push = pkgs.writeShellApplication {
    name = "static-rules-pre-push";
    runtimeInputs = [ pkgs.git pkgs.gnutar pkgs.diffutils pkgs.coreutils ];
    text = builtins.readFile ./scripts/git-hooks/static-rules-pre-push.sh;
  };

  # core.hooksPath に置く共通のフック。共通の処理のあと、リポジトリ自身の hooks/<名前> を呼ぶ。
  # 置くだけで git のふるまいが変わる push-to-checkout と proc-receive だけは入れない。
  git-hook-dispatch = pkgs.writeShellApplication {
    name = "git-hook-dispatch";
    runtimeInputs = [ pkgs.git pkgs.git-lfs pkgs.coreutils pkgs.gnugrep static-rules-pre-push ];
    text = builtins.readFile ./scripts/git-hooks/dispatch.sh;
  };
  gitHookNames = [
    "applypatch-msg" "pre-applypatch" "post-applypatch"
    "pre-commit" "pre-merge-commit" "prepare-commit-msg" "commit-msg" "post-commit"
    "pre-rebase" "post-checkout" "post-merge" "pre-push" "post-rewrite"
    "reference-transaction" "post-index-change" "pre-auto-gc" "sendemail-validate"
    "pre-receive" "update" "post-receive" "post-update"
    "p4-changelist" "p4-prepare-changelist" "p4-post-changelist" "p4-pre-submit"
  ];
  git-hooks = pkgs.runCommand "git-hooks" { } (
    "mkdir -p $out\n"
    + lib.concatMapStrings (n: "ln -s ${lib.getExe git-hook-dispatch} $out/${n}\n") gitHookNames
  );
in
{
  # gh・git の認証を ghtkn(GitHub App の短命のトークン)に寄せる。gh は包み(PATH の gh)になる
  imports = [ ./ghtkn.nix ];

  home.stateVersion = "25.05";
  home.username = "shiroino";
  home.homeDirectory = "/Users/shiroino";

  # emSign を除外した nix-darwin 管理の CA バンドルを、Nix 外のツールにも使わせる。
  # NODE_OPTIONS=--use-openssl-ca は Claude Code(公式インストーラー版)の TLS を壊すため設定しない。
  home.sessionVariables = {
    SSL_CERT_FILE = "/etc/ssl/certs/ca-certificates.crt";
    CURL_CA_BUNDLE = "/etc/ssl/certs/ca-certificates.crt";
    GIT_SSL_CAINFO = "/etc/ssl/certs/ca-certificates.crt";
    REQUESTS_CA_BUNDLE = "/etc/ssl/certs/ca-certificates.crt";
    PIP_CERT = "/etc/ssl/certs/ca-certificates.crt";
  };

  # subscope:開発系サブスクのクオータの使い方を測る。消費率は窓ごとの余りを見るためにこまめに、
  # GitHub の API を何十回も呼ぶ Action の artifact と課金の明細はたまに集める。
  # claude(公式インストーラー版)は ~/.local/bin にあり、gh は subscope の wrapper が持つ(PATH の gh の包みは通らない)。
  # gh を呼ぶのは github のジョブだけ(actions・github)。読むだけなので、ghtkn exec で read の App のトークンを
  # GH_TOKEN に入れて流す(Actions R・Metadata R と、課金の明細に Account の Plan R)。agent が閉じている間の回は失敗し、
  # 次の回で埋まる。App のトークンで課金の明細が読めなければ、subscopeGh を "upstream" にして gh のログイン
  # (OAuth、gh-upstream の設定の場所)に戻す(docs/ghtkn.md)。
  launchd.agents = let
    subscopeGh = "app"; # "app" | "upstream"
    subscope = lib.getExe subscopePkg;
    subscopeAgent = name: interval: sources: { gh ? false }: {
      enable = true;
      config = {
        ProgramArguments =
          lib.optionals (gh && subscopeGh == "app") [ ghtknShared.ghtkn "exec" "-e" "GH_TOKEN:${ghtknShared.appNames.read}" "--" ]
          ++ [ subscope "collect" ] ++ lib.concatMap (s: [ "--only" s ]) sources;
        StartInterval = interval;
        RunAtLoad = true;
        ProcessType = "Background";
        LowPriorityIO = true;
        EnvironmentVariables = {
          PATH = "${config.home.homeDirectory}/.local/bin:/usr/bin:/bin";
        } // lib.optionalAttrs (gh && subscopeGh == "upstream") {
          GH_CONFIG_DIR = ghtknShared.ghUpstreamConfigDir;
        };
        StandardOutPath = "/dev/null";
        StandardErrorPath = "${config.home.homeDirectory}/Library/Logs/subscope-${name}.log";
      };
    };
  in {
    subscope-quota = subscopeAgent "quota" 900 [ "claude-usage" "claude" "codex" ] { };
    subscope-github = subscopeAgent "github" 21600 [ "actions" "github" ] { gh = true; };
  };

  # パッケージ
  home.packages = with pkgs; [
    subscopePkg
    terrierPkg
    # Git
    git
    git-lfs
    # gh は ghtkn.nix の包み
    gitleaks

    # エディタ
    neovim

    # 言語・ランタイム
    nodejs_22
    pnpm
    python3
    uv
    ruby_3_4
    # Claude Code の rust-analyzer-lsp プラグインが PATH から rust-analyzer を起動する。
    # rust-analyzer は cargo metadata を呼ぶので、cargo と rustc も PATH に要る
    # (各リポジトリの devShell の外で起動した Claude Code でも動くようにする)。
    # 標準ライブラリのソースの場所(RUST_SRC_PATH)は、rust-analyzer のラッパーが自分の
    # ビルドに合うものを既定にするので、home.sessionVariables には書かない(書くと、開いたままの
    # シェルや devShell に古い場所が残る)。
    # devShell の Rust のバージョンがここと違うリポジトリでは、ここの rust-analyzer が
    # devShell の cargo・rustc と組になり、標準ライブラリの診断が合わないことがある。
    # そのリポジトリでは、devShell に rust-analyzer を入れる(PATH で先に見つかる)。
    # devShell の外で起動した Claude Code では、rust-analyzer が、ここの cargo・rustc で
    # cargo metadata と cargo check を実行する。リポジトリが固定した Rust のバージョン
    # (rust-toolchain.toml や devShell のもの)は見ないので、それより新しい Rust や nightly が
    # 要るリポジトリでは、診断が devShell のビルドと合わず、target/ に別のバージョンの成果物もできる。
    # そのリポジトリでは、Claude Code を nix develop の中で起動する。
    rust-analyzer
    cargo
    rustc
    biome
    tenv

    # CLI ツール
    ripgrep
    jq
    tree
    coreutils
    ffmpeg
    imagemagick

    # Nix リンター
    statix
    deadnix

    # 自作スクリプト
    repo-baseline
    repo-new
    watch-prs
    merge-when-green
  ];

  # npm グローバルパッケージ用 prefix（nix の store は read-only のため）
  home.file.".npmrc".text = ''
    prefix=~/.npm-global
  '';

  home.file.".safe-chain/config.json".text = builtins.toJSON {
    minimumPackageAgeHours = 48;
  };

  home.activation.installNpmGlobals = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    export PATH="${pkgs.nodejs_22}/bin:$PATH"
    NPM_CONFIG_PREFIX="$HOME/.npm-global" ${pkgs.nodejs_22}/bin/npm install -g @aikidosec/safe-chain@1.5.32 secretlint @secretlint/secretlint-rule-preset-recommend 2>/dev/null || true
  '';

  home.activation.configureCodexFonts = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    ${pkgs.python3}/bin/python ${./config/codex/apply-fonts.py} \
      "$HOME/.codex/config.toml" \
      "${codexFontFamily}"
  '';

  home.activation.configureInputSources = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    run ${pkgs.python3}/bin/python ${./config/macos/configure-input-sources.py}
  '';

  # Starship
  programs.starship = {
    enable = true;
    enableZshIntegration = true;
  };

  # Zsh
  programs.zsh = {
    enable = true;
    autosuggestion.enable = true;
    syntaxHighlighting.enable = true;
    history = {
      extended = true;
      share = true;
    };
    completionInit = "autoload -U compinit && compinit -u";
    # Rex: Rex の端末では REX_BIN_DIR に rex CLI の場所が入るが、
    # nix-darwin の /etc/zshenv が PATH を作り直して消すので、先頭に足し直す
    # (https://www.superlogical.com/rex/docs/automate/cli)。
    # 対話でない zsh -c でも効くよう ~/.zshenv に置く。入れ子のシェルで重ならないよう、
    # 既にあるものを除いてから先頭に置く。Rex の更新で消えたフォルダは足さない
    envExtra = ''
      if [[ -n "$REX_BIN_DIR" && -d "$REX_BIN_DIR" ]]; then
        path=("$REX_BIN_DIR" ''${path:#$REX_BIN_DIR})
      fi
    '';
    initContent = ''
      # 単語の入力途中でもTab補完を有効化
      setopt complete_in_word
      # 補完候補をハイライト
      zstyle ':completion:*:default' menu select=1
      # キャッシュの利用による補完の高速化
      zstyle ':completion::complete:*' use-cache true
      # 大文字、小文字を区別せず補完する
      zstyle ':completion:*' matcher-list 'm:{a-z}={A-Z}'
      # 補完リストの表示間隔を狭くする
      setopt list_packed
      # コマンドの打ち間違いを指摘してくれる
      setopt correct
      SPROMPT="correct: $RED%R$DEFAULT -> $GREEN%r$DEFAULT ? [Yes/No/Abort/Edit] => "

      # PATH
      export PATH="$HOME/.npm-global/bin:$HOME/.local/bin:$PATH"

      # Homebrew (managed by nix-darwin)
      if [ -x /opt/homebrew/bin/brew ]; then
        eval "$(/opt/homebrew/bin/brew shellenv)"
      fi

      # Apollo Rover / Router
      [ -f "$HOME/.rover/env" ] && source "$HOME/.rover/env"
      [ -f "$HOME/.router/env" ] && source "$HOME/.router/env"

      # Safe Chain
      printSafeChainWarning() {
        printf "\033[43;30mWarning:\033[0m safe-chain is not available to protect you from installing malware. %s will run without it.\n" "$1"
        printf "Install safe-chain by using \033[36mnpm install -g @aikidosec/safe-chain\033[0m.\n"
      }

      wrapSafeChainCommand() {
        local original_cmd="$1"

        if ! type -f "$original_cmd" > /dev/null 2>&1; then
          command "$@"
          return $?
        fi

        if command -v safe-chain > /dev/null 2>&1; then
          safe-chain "$@"
        else
          printSafeChainWarning "$original_cmd"
          command "$@"
        fi
      }

      npx() { wrapSafeChainCommand "npx" "$@"; }
      yarn() { wrapSafeChainCommand "yarn" "$@"; }
      pnpm() { wrapSafeChainCommand "pnpm" "$@"; }
      pnpx() { wrapSafeChainCommand "pnpx" "$@"; }
      rush() { wrapSafeChainCommand "rush" "$@"; }
      rushx() { wrapSafeChainCommand "rushx" "$@"; }
      bun() { wrapSafeChainCommand "bun" "$@"; }
      bunx() { wrapSafeChainCommand "bunx" "$@"; }
      pip() { wrapSafeChainCommand "pip" "$@"; }
      pip3() { wrapSafeChainCommand "pip3" "$@"; }
      uv() { wrapSafeChainCommand "uv" "$@"; }
      uvx() { wrapSafeChainCommand "uvx" "$@"; }
      poetry() { wrapSafeChainCommand "poetry" "$@"; }
      python() { wrapSafeChainCommand "python" "$@"; }
      python3() { wrapSafeChainCommand "python3" "$@"; }
      pipx() { wrapSafeChainCommand "pipx" "$@"; }

      npm() {
        if [[ "$1" == "-v" || "$1" == "--version" ]] && [[ $# -eq 1 ]]; then
          command npm "$@"
          return
        fi

        wrapSafeChainCommand "npm" "$@"
      }
    '';
  };

  # Git
  programs.git = {
    enable = true;
    lfs.enable = true;
    settings = {
      user = {
        name = "shiroino";
        email = "44906150+shiroinock@users.noreply.github.com";
      };
      init.defaultBranch = "main";
      push.autoSetupRemote = true;
      pull.rebase = true;
      core.hooksPath = "${git-hooks}";
      # github.com の認証は ghtkn.nix
    };
  };

  # 設定ファイル
  xdg.configFile."starship.toml".source = ./config/starship.toml;
  # Karabiner-Elements は GUI から karabiner.json を書き換える(一時ファイルに書いて置き換える)ので、
  # Nix store の読み取り専用コピーではなく、dotfiles の作業ツリーにあるディレクトリごとリンクする。
  # GUI で変えた内容はそのまま config/karabiner/ に入り、git で差分を見てコミットできる。
  xdg.configFile."karabiner".source =
    config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/dotfiles/config/karabiner";
  xdg.configFile."wezterm/wezterm.lua".source = ./config/wezterm/wezterm.lua;
  xdg.configFile."wezterm/keybinds.lua".source = ./config/wezterm/keybinds.lua;
  home.file."Library/Application Support/com.mitchellh.ghostty/config.ghostty".source =
    ./config/ghostty/config.ghostty;
}
