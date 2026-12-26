# terrier(資料の置き場の CLI)の受付箱の処理と X の取り込みを launchd に入れる nix-darwin のモジュール。
# 置き場の root は iCloud Drive の中なので、パスに空白が入る(モジュールは文字列のまま plist に書く)。
# 要約(summarize)と X の見回り(x.rescan)は有効にしない。
# 外すときは、import を外して switch したあとに、手で `launchctl unload` して
# ~/Library/LaunchAgents/dev.shiroinock.terrier.*.plist を消す(nix-darwin は、ほかにユーザーの agent や
# launchd.user.envVariables が無いと、消えた agent の後始末を飛ばす。世代を戻したときも同じ)。
# 手元の設定(~/.config/terrier/config.toml と x.env.tpl)はここでは作らない・上書きしない。
{ config, lib, ... }:
let
  user = config.system.primaryUser;
  home = config.users.users.${user}.home;
  logDir = "${home}/Library/Logs/terrier";
in
{
  services.terrier = {
    enable = true;
    root = "${home}/Library/Mobile Documents/com~apple~CloudDocs/terrier";
    logFile = "${logDir}/ingest.log";
    x = {
      enable = true;
      logFile = "${logDir}/x-sync.log";
    };
  };

  # launchd はログの親のフォルダを作らず、無いと起動できない。agent を読み込む(launchd)より前に作る。
  system.activationScripts.extraActivation.text = ''
    sudo --user=${user} -- mkdir -p ${lib.escapeShellArg logDir}
  '';
}
