{
  description = "shiroino's dotfiles";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";
    nix-darwin = {
      url = "github:LnL7/nix-darwin";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # 開発系サブスクのクオータの使い方を測る CLI(home.nix で定期的に集める)
    subscope = {
      url = "github:shiroinock/subscope";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs = { nixpkgs, nix-darwin, home-manager, subscope, ... }: {
    # gh の包み(ghtkn.nix)の判定の試験。gh と ghtkn を偽物に差し替えて流す
    checks.aarch64-darwin.gh-ghtkn =
      nixpkgs.legacyPackages.aarch64-darwin.callPackage ./scripts/gh-ghtkn-check.nix { };

    darwinConfigurations."MacBook-Air" = nix-darwin.lib.darwinSystem {
      system = "aarch64-darwin";
      modules = [
        ./system.nix
        ./github-runner.nix
        home-manager.darwinModules.home-manager
        (_: {
          home-manager.useGlobalPkgs = true;
          home-manager.extraSpecialArgs = {
            subscopePkg = subscope.packages.aarch64-darwin.default;
          };
          home-manager.useUserPackages = true;
          home-manager.backupFileExtension = "backup";
          home-manager.users.shiroino = import ./home.nix;
          users.users.shiroino.home = "/Users/shiroino";
        })
      ];
    };
  };
}
