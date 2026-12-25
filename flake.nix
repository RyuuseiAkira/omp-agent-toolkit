{
  description = "OMP toolkit for NixOS";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    omp.url = "github:can1357/oh-my-pi/nix-release";
    qmd.url = "github:tobi/qmd";
  };

  outputs = { nixpkgs, home-manager, omp, qmd, ... }:
    let
      home = import ./linux/home.nix { inherit omp qmd; };
      pkgs = nixpkgs.legacyPackages.x86_64-linux;
    in {
      homeManagerModules.default = home;
      nixosModules.default = import ./linux/system.nix;
      checks.x86_64-linux.home = (home-manager.lib.homeManagerConfiguration {
        inherit pkgs;
        modules = [ home {
          home.username = "ci";
          home.homeDirectory = "/home/ci";
          home.stateVersion = "26.05";
        } ];
      }).activationPackage;
    };
}
