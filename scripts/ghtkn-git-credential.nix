# git の credential helper(scripts/ghtkn-git-credential.sh)を作る。ghtkn.nix と flake の checks から使う。
{ lib, writeShellApplication, ghtkn, owner }:
writeShellApplication {
  name = "ghtkn-git-credential";
  text = ''
    GHTKN=${lib.getExe ghtkn}
    GHTKN_OWNER=${lib.escapeShellArg owner}
  '' + builtins.readFile ./ghtkn-git-credential.sh;
}
