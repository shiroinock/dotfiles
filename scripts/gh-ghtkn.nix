# gh の包み(scripts/gh-ghtkn.sh)を作る。home の ghtkn.nix と、flake の checks(偽の gh・ghtkn での試験)から使う。
{ lib, writeShellApplication, git, gh, ghtkn, owner, apps }:
writeShellApplication {
  name = "gh";
  runtimeInputs = [ git ];
  text = ''
    GH=${lib.getExe gh}
    GHTKN=${lib.getExe ghtkn}
    GHTKN_OWNER=${lib.escapeShellArg owner}
    GHTKN_APP_NONE=${lib.escapeShellArg apps.none}
    GHTKN_APP_READ=${lib.escapeShellArg apps.read}
    GHTKN_APP_WRITE=${lib.escapeShellArg apps.write}
  '' + builtins.readFile ./gh-ghtkn.sh;
}
