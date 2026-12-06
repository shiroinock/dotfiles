# garenne(非公開)の CI の aarch64-darwin を、この Mac で流す self-hosted runner。
#
# - 登録はリポジトリ単位で shiroinock/garenne だけ。公開リポジトリには付けない
#   (フォークの PR が、この Mac でコードを走らせるため)。
# - job は専用のユーザー _github-runner(nix-darwin が作る。管理者でない)で走る。
#   shiroino のホーム・鍵・1Password・ghtkn には触れない。
# - 作業場所は runner の既定(/var/lib/github-runners/_work/garenne)、
#   状態は /var/lib/github-runners/garenne、ログは /var/log/github-runners/garenne。
# - nix はこの Mac の nix daemon を使う(PATH に config.nix.package が入る)。
#
# 登録のトークンは tokenFile に置く(値は nix store に入れない)。手順は docs/github-runner.md。
{ lib, ... }:
{
  services.github-runners.garenne = {
    enable = true;
    url = "https://github.com/shiroinock/garenne";
    tokenFile = "/var/lib/github-runners/garenne.token";
    # 既定のラベル(self-hosted・macOS・ARM64)に、garenne 専用の名前を足す。
    extraLabels = [ "garenne-darwin" ];
    # 同じ名前の runner が GitHub に残っていたら置き換える(登録し直しのとき)。
    replace = true;
    # 属性名 garenne が runner の名前と、状態・作業場所・ログのパスになる。
    # nix-darwin のモジュールは ephemeral でないとき KeepAlive を落とす(null になる)ので、
    # 失敗で終わったら起動し直すよう、ここで決める。直らない失敗(登録が消えた、トークンが無い)で
    # 空回りしても GitHub とログを叩きすぎないよう、間は 5 分あける。
    serviceOverrides = {
      KeepAlive = lib.mkForce { SuccessfulExit = false; };
      ThrottleInterval = lib.mkForce 300;
    };
  };
}
