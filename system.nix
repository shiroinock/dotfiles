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
    casks = [
      "azookey"
      "blender"
      "ghostty"
      "karabiner-elements"
      # bare "orca" is the unrelated Plotly cask
      "stablyai/orca/orca"
      "raycast"
    ];
    # 古い nix-darwin は Homebrew 7 で消えた --cleanup を使っていたので "none" にした。
    # 今の nix-darwin は brew bundle cleanup を使う。自動で消すようにするかは別に決める。
    onActivation.cleanup = "none";
  };

  # macOS システム設定
  security.pam.services.sudo_local.touchIdAuth = true;

  # zsh
  programs.zsh.enable = true;
  programs.zsh.enableCompletion = false; # Home Manager 側で compinit -u を使う
  environment.pathsToLink = [ "/share/zsh" ];

  # nix-darwin のバージョン管理用
  system.stateVersion = 6;
}
