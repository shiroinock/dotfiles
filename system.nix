{ pkgs, ... }: {
  # プライマリユーザー
  system.primaryUser = "shiroino";

  # Nix の設定
  nix.settings.experimental-features = [ "nix-command" "flakes" ];
  nixpkgs.config.allowUnfree = true;

  # eMudhra intermediate CA compromise (2026-10)
  # curl 2026-10-20 で G3/C1/C3 が除外済み。G1 も同系統のため併せて除外する。
  # nixpkgs の cacert も G3/C1/C3 を外したので、ここでは残る G1 だけを除外する
  # (cert store に無い名前を並べると nss-cacert のビルドが落ちる)。
  # 名前は certdata.txt の CKA_LABEL と一致させる必要がある。
  security.pki.caCertificateBlacklist = [
    "emSign Root CA - G1"
  ];

  # Fonts
  fonts.packages = with pkgs; [
    plemoljp-nf
  ];

  # Homebrew（GUI アプリ用）
  homebrew = {
    enable = true;
    taps = [
      "stablyai/orca"
    ];
    brews = [
      "sane-backends"
    ];
    casks = [
      # ~/.claude/bin/op が /opt/homebrew/bin/op を呼ぶ
      "1password-cli"
      "azookey"
      "blender"
      "ghostty"
      "karabiner-elements"
      # bare "orca" is the unrelated Plotly cask
      "stablyai/orca/orca"
      "raycast"
    ];
    # ここに書いていない formula・cask は、switch のときに brew bundle --force-cleanup で消える。
    # 手で入れたものも消えるので、残したいものはここに足す。
    onActivation.cleanup = "uninstall";
  };

  # Tailscale(外から Orca mobile でつなぐため)。
  # launchd のデーモンなので、ログインの前から常駐する。Mac の App 版(cask)は併用しない。
  # 初回は `sudo tailscale up` でログインする。
  services.tailscale.enable = true;

  # macOS システム設定
  security.pam.services.sudo_local.touchIdAuth = true;

  # zsh
  programs.zsh.enable = true;
  programs.zsh.enableCompletion = false; # Home Manager 側で compinit -u を使う
  environment.pathsToLink = [ "/share/zsh" ];

  # nix-darwin のバージョン管理用
  system.stateVersion = 6;
}
