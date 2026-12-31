{
  description = "An Undia application";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    undia.url = "github:lomenzel/Undia";
  };

  nixConfig = {
    extra-substituters = [ "https://undia.cachix.org" ];
    extra-trusted-public-keys = [
      "undia.cachix.org-1:iFFA3ue7Zgm0gkfankB5eMlwawhBVg6em3IuxNuxzsU="
    ];
  };

  outputs =
    {
      self,
      nixpkgs,
      undia,
    }:
    let
      systems = [
        "x86_64-linux"
        "aarch64-linux"
      ];
      eachSystem =
        f:
        nixpkgs.lib.genAttrs systems (
          system:
          f {
            inherit system;
            pkgs = import nixpkgs {
              inherit system;
              overlays = [ undia.overlays.default ];
            };
          }
        );
    in
    {
      packages = eachSystem (
        { pkgs, ... }:
        {
          default = pkgs.undiaPlatform.buildApplication {
            src = ./src;
          };
        }
      );
    };
}
