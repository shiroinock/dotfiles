# gh-route:`<包み> gh <引数…>` の形で呼ばれて、先頭の gh を外し、gh の包み(ghBin)に引数をそのまま渡す。
# hunk-review の [gh] wrapper に置く。home の ghtkn.nix と、flake の checks から使う。
{ lib, writeShellApplication, ghBin }:
writeShellApplication {
  name = "gh-route";
  text = ''
    if [ "''${1:-}" != gh ]; then
      echo "gh-route: 先頭の引数は gh にする(gh-route gh <引数…>)" >&2
      exit 2
    fi
    shift
    exec ${lib.escapeShellArg ghBin} "$@"
  '';
}
