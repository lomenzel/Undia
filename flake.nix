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
          { system, pkgs }:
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
            counterFuzz = pkgs.runCommand "counter-fuzz" { } ''
              set -e
              appSo=$(find ${self'.counter.appLib}/lib -maxdepth 1 -name '*.so' | head -n 1)
              test -n "$appSo" || { echo "no .so library in ${self'.counter.appLib}/lib"; exit 1; }

              for seed in 1 42 1337; do
                tmpStorage=$(mktemp -d)
                UNDIA_APP_LIB="$appSo" \
                UNDIA_STORAGE_DIR="$tmpStorage" \
                QT_QPA_PLATFORM=offscreen \
                LC_ALL=C.UTF-8 \
                  ${self'.counter.runtime}/bin/undia-kirigami-fuzz --steps 500 --seed "$seed"
                rm -rf "$tmpStorage"
              done
              mkdir -p $out
              touch $out/done
            '';
          }
        );

      packages = eachSystem (
        { pkgs, ... }:
        let
          documentation = import ./core/lib/documentation.nix { lib = pkgs.lib; };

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

          uiComponents = reactiveEval.config.uiComponents;
          effectEntries = reactiveEval.config.effectEntries;
          subscriptionEntries = reactiveEval.config.subscriptionEntries;

          generatedReactiveDocs =
            prefix:
            documentation.docEntries (prefix ++ [ "UI" ]) uiComponents
            // documentation.docEntries (prefix ++ [ "Effects" ]) effectEntries
            // documentation.docEntries (prefix ++ [ "Sub" ]) subscriptionEntries;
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
                "uiComponents"
                "effectEntries"
                "subscriptionEntries"
              ];
            }).optionsJSON;
          docsReactive =
            (pkgs.nixosOptionsDoc {
              warningsAreErrors = true;
              options = builtins.removeAttrs (reactiveEval.options // generatedReactiveDocs [ ]) [
                "_module"
                "uiComponents"
                "effectEntries"
                "subscriptionEntries"
              ];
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
