{ pkgs, lievreTerm, ... }: {
  # プライマリユーザー
  system.primaryUser = "shiroino";

  # Nix の設定
  nix.settings.experimental-features = [ "nix-command" "flakes" ];
  # 毎週日曜の 3:15 に root で流す(スリープ中なら、起きたときに流れる)。
  # 14 日前に使っていた世代と、それより新しい世代は残る。もっと前の世代には rollback できなくなる。
  nix.gc = {
    automatic = true;
    options = "--delete-older-than 14d";
  };
  # Nix のビルドと検査を、人が触っているアプリより後に回す(Mac が空いていれば、速さはほとんど変わらない)。
  # nix.daemonProcessType = "Background" は、省電力のコアだけに閉じ込められて検査が大きく遅れうるので使わない。
  launchd.daemons.nix-daemon.serviceConfig.Nice = 10;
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
    # 端末の字体。PlemolJP は ⌘ が全角の幅で、端末では次の字に重なる
    lievreTerm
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
      # 動画プレーヤー。QuickTime Player が再生できない AV1・VP9・mkv を再生する(M2 には AV1 のハードウェアデコードが無い)
      "iina"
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
  # launchd のデーモンなので、ログインの前から常駐する。
  # App 版(cask・App Store・単体の Tailscale.app)とは併用しない(/etc/resolver/ts.net を取り合う)。
  # 初回は `sudo tailscale up --operator=$USER` でログインする。
  # 約 180 日でノードキーが切れるので、管理画面でこの Mac のキーの期限切れを無効にする。
  services.tailscale.enable = true;
  launchd.daemons.tailscaled.serviceConfig = {
    KeepAlive = true;
    StandardErrorPath = "/var/log/tailscaled.log";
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
