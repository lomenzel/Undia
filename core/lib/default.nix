{ lib, ... }:
{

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
}
