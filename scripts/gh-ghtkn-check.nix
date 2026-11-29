# nix flake check で流す、gh の包みの判定の試験。gh と ghtkn を偽物に差し替える。
{ lib, runCommand, writeShellApplication, callPackage, git }:
let
  fakeGh = writeShellApplication {
    name = "gh";
    text = ''
      if [ -n "''${GH_TOKEN:-}" ]; then echo "gh token=set"; else echo "gh token=unset"; fi
      if [ -n "''${GH_GHTKN_ARGV:-}" ]; then
        printf 'argv='; printf '[%s]' "$@"; echo
      fi
    '';
  };
  fakeGhtkn = writeShellApplication {
    name = "ghtkn";
    text = ''
      [ "$1" = exec ] && [ "$2" = -e ] && [ "$4" = -- ] || { echo "unexpected ghtkn args: $*"; exit 1; }
      echo "ghtkn $3"
      shift 4
      GH_TOKEN=dummy exec "$@"
    '';
  };
  wrapper = callPackage ./gh-ghtkn.nix {
    gh = fakeGh;
    ghtkn = fakeGhtkn;
    owner = "shiroinock";
    apps = { none = "shiroinock/none"; read = "shiroinock/read"; write = "shiroinock/write"; };
  };
in
runCommand "gh-ghtkn-test" { nativeBuildInputs = [ git ]; } ''
  set -o pipefail
  bash ${./gh-ghtkn-test.sh} ${lib.getExe wrapper} | tee $out
''
