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
  # gh-route の試験:標準入力と引数をそのまま出す偽の gh を包みの下に置く
  fakeGhStdin = writeShellApplication {
    name = "gh";
    text = ''
      if [ -n "''${GH_TOKEN:-}" ]; then echo "gh token=set"; else echo "gh token=unset"; fi
      printf 'argv='; printf '[%s]' "$@"; echo
      case " $* " in *" --input "*) echo "stdin=$(cat)" ;; esac
      exit "''${FAKE_GH_EXIT:-0}"
    '';
  };
  wrapperStdin = callPackage ./gh-ghtkn.nix {
    gh = fakeGhStdin;
    ghtkn = fakeGhtkn;
    owner = "shiroinock";
    apps = { none = "shiroinock/none"; read = "shiroinock/read"; write = "shiroinock/write"; };
  };
  route = callPackage ./gh-route.nix { ghBin = lib.getExe wrapperStdin; ghtknBin = lib.getExe fakeGhtkn; readApp = "shiroinock/read"; };
  fakeGhtknGit = writeShellApplication {
    name = "ghtkn";
    text = ''
      [ "$1" = git-credential ] && [ "$2" = get ] || { echo "unexpected ghtkn args: $*"; exit 1; }
      path=$(sed -n 's/^path=//p')
      echo "ghtkn path=$path app=''${GHTKN_GIT_APP:-}"
    '';
  };
  gitCredential = callPackage ./ghtkn-git-credential.nix { ghtkn = fakeGhtknGit; owner = "shiroinock"; };
in
runCommand "gh-ghtkn-test" { nativeBuildInputs = [ git ]; } ''
  set -o pipefail
  bash ${./gh-ghtkn-test.sh} ${lib.getExe wrapper} | tee $out
  bash ${./ghtkn-git-credential-test.sh} ${lib.getExe gitCredential} | tee -a $out
  bash ${./gh-route-test.sh} ${lib.getExe route} | tee -a $out
''
