{ pkgs, inputs, ... }:
let
  lib = pkgs.lib;

  mkUndiaIR =
    {
      modules,
      specialArgs ? { },
      ...
    }:
    let
      ir =
        (lib.evalModules {
          inherit specialArgs;
          modules = modules ++ [
            ../modules/default.nix
          ];
        }).config;
    in
    {
      inherit (ir)
        meta
        init
        reactive
        ;
    };
in
{
  inherit mkUndiaIR;

  buildApplication =
    {
      modules ? throw "You must provide a list of modules to build an application.",
      target ? pkgs.undiaPlatform.targets.kirigami,
      extraTargets ? pkgs.undiaPlatform.targets,
      useUpstreamNix ? (!builtins.hasAttr "reify" builtins) || !builtins.hasAttr "sameFunction" builtins,
      extraInputs ? { },
      extraOverlays ? [ ],
      src ? null,
      mainFile ? "app.nix",
    }:
    (
      if useUpstreamNix then
        if src == null then
          throw "You must provide a source directory instead of modules when using upstream nix compatibility mode."
        else

          pkgs.callPackage ./upstreamCompat.nix {
            inherit (inputs)
              nixFork
              nixpkgs
              wechselbalg
              self
              ;
            inherit
              inputs
              src
              mainFile
              target
              extraTargets
              pkgs
              extraInputs
              extraOverlays
              ;
            inherit (pkgs.undiaPlatform) buildApplication;
          }

      else
        let
          modules' = if src != null then [ (import ("${src}/${mainFile}")) ] else modules;
          ir = mkUndiaIR {
            modules = modules';
            specialArgs = { inherit pkgs; };
          };

          app = target.buildApplication ir;
        in
        (app.overrideAttrs (old: {
          passthru = (old.passthru or { }) // {
            extraTargets =
              old.passthru.extraTargets or { }
              // (lib.mapAttrs (
                name: target:
                target.buildApplication (mkUndiaIR {
                  modules = modules';
                  specialArgs = { inherit pkgs; };
                })
              ) extraTargets);
          };
        }))
    );

}
