{
  description = "shiroino's dotfiles";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";
    # Kando 用に別に固定していた nixpkgs。本体の nixpkgs が追いついたので、
    # 次の整理で外して pkgs.kando に戻す予定(この入力は今は上げない)。
    nixpkgs-kando.url = "github:NixOS/nixpkgs/nixpkgs-unstable";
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

  outputs = { nixpkgs, nixpkgs-kando, nix-darwin, home-manager, subscope, ... }: {
    darwinConfigurations."MacBook-Air" = nix-darwin.lib.darwinSystem {
      system = "aarch64-darwin";
      modules = [
        ./system.nix
        home-manager.darwinModules.home-manager
        ({ lib, ... }: {
          home-manager.useGlobalPkgs = true;
          home-manager.extraSpecialArgs = {
            kandoPkgs = nixpkgs-kando.legacyPackages.aarch64-darwin;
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
