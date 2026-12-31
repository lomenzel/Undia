{
  description = "Undia – write your apps in nix";
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    treefmt-nix.url = "github:numtide/treefmt-nix";
    wechselbalg.url = "github:lomenzel/wechselbalg";
    nixFork.url = "github:lomenzel/nix";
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
      treefmt-nix,
      wechselbalg,
      ...
    }@inputs:
    let
      eachSystem =
        f:
        nixpkgs.lib.genAttrs nixpkgs.lib.systems.flakeExposed (
          system:
          f {
            inherit system;
            pkgs = import nixpkgs {
              inherit system;
              overlays = [
                self.overlays.default
              ];
            };
          }
        );
      treefmtEval = eachSystem ({ pkgs, ... }: treefmt-nix.lib.evalModule pkgs ./treefmt.nix);
      coreLib = import ((builtins.path { path = ./core; }) + "/lib");
    in
    {
      overlays.default = nixpkgs.lib.composeManyExtensions [
        wechselbalg.overlays.default
        (
          final: prev:
          let
            platform = import ./core/platform {
              pkgs = final;
              inherit inputs;
            };
          in
          {
            lib = prev.lib.extend (
              lfinal: lprev:
              coreLib {
                lib = lfinal;
              }
            );

            undiaPlatform = final.lib.recursiveUpdate (prev.undiaPlatform or { }) ({
              inherit (platform) buildApplication mkUndiaIR;
              targets = (prev.undiaPlatform.targets or { }) // {
                kirigami = import ./targets/kirigami {
                  inherit (final) lib;
                  pkgs = final;
                  inherit self;
                };
              };
            });
          }
        )
      ];
      formatter = eachSystem ({ system, ... }: treefmtEval.${system}.config.build.wrapper);
      checks =

        eachSystem (
          { system, ... }:
          let
            self' = self.packages.${system};
          in
          {
            fmt = treefmtEval.${system}.config.build.check self;
            inherit (self')
              counter
              docsApp
              docsReactive
              website
              ;
          }
        );

      packages = eachSystem (
        { pkgs, ... }:
        let
          documentation = import ./core/lib/documentation.nix { lib = pkgs.lib; };
          uiComponents = import ./core/modules/view/ui/components.nix { lib = pkgs.lib; };
          effectEntries = import ./core/modules/view/effects/registry.nix { lib = pkgs.lib; };
          subscriptionEntries = import ./core/modules/view/subscriptions/registry.nix { lib = pkgs.lib; };

          generatedReactiveDocs =
            prefix:
            documentation.docEntries (prefix ++ [ "UI" ]) uiComponents
            // documentation.docEntries (prefix ++ [ "Effects" ]) effectEntries
            // documentation.docEntries (prefix ++ [ "Sub" ]) subscriptionEntries;

          appEval = pkgs.lib.evalModules {
            modules = [
              ./core/modules/default.nix
              {
                config._module.check = false;
              }
            ];
          };
          reactiveEval = pkgs.lib.evalModules {
            modules = [
              (pkgs.lib.evalModules { modules = [ ./core/modules/default.nix ]; }).config.reactive
              {
                config._module.check = false;
              }
            ];
          };
        in
        rec {
          default = counter;
          counter = pkgs.undiaPlatform.buildApplication {
            src = ./examples/counter;
          };
          website = import ./website {
            inherit pkgs docsApp docsReactive;
          };
          docsApp =
            (pkgs.nixosOptionsDoc {
              warningsAreErrors = true;
              options = builtins.removeAttrs (appEval.options // generatedReactiveDocs [ "reactive" ]) [
                "_module"
              ];
            }).optionsJSON;
          docsReactive =
            (pkgs.nixosOptionsDoc {
              warningsAreErrors = true;
              options = builtins.removeAttrs (reactiveEval.options // generatedReactiveDocs [ ]) [ "_module" ];
            }).optionsJSON;
        }
      );

      templates.default = {
        path = ./templates/default;
        description = "Minimal Undia desktop application";
        welcomeText = ''
          Created a new Undia project!

          Edit `src/app.nix`, then run:
            nix run
        '';
      };
    };
}
