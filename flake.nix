{
  description = "Lightweight macOS menu bar utility that keeps your Mac awake";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";
  };

  outputs =
    { self, nixpkgs }:
    let
      systems = [ "aarch64-darwin" ];
      forAllSystems = nixpkgs.lib.genAttrs systems;
      mkPackage = pkgs: pkgs.callPackage ./package.nix { };
      darwinModule = import ./nix/module.nix { inherit self; };
      homeManagerModule = import ./nix/module.nix {
        inherit self;
        homeManager = true;
      };
    in
    {
      packages = forAllSystems (
        system:
        let
          pkgs = nixpkgs.legacyPackages.${system};
          crank = mkPackage pkgs;
        in
        {
          inherit crank;
          default = crank;
        }
      );

      overlays.default = final: _prev: {
        crank = mkPackage final;
      };

      darwinModules = {
        crank = darwinModule;
        default = darwinModule;
      };

      homeManagerModules = {
        crank = homeManagerModule;
        default = homeManagerModule;
      };

      apps = forAllSystems (system: {
        default = {
          type = "app";
          program = "${self.packages.${system}.default}/bin/crank";
        };
      });

      checks = forAllSystems (system: {
        default = self.packages.${system}.default;
      });
    };
}
