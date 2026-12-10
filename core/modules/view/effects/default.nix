{ lib, config, ... }:
let
  inherit (lib)
    mkOption
    types
    mkDefault
    foldl'
    recursiveUpdate
    ;
in
{
  imports = [
    ./storage.nix
    ./time.nix
  ];

  options = {
    Effects = mkOption {
      type = types.lazyAttrsOf types.raw;
      default = { };
      description = "Available effect constructors and composition combinators";
    };

  };

  config = {
    Effects = {
      noop = mkDefault {
        type = "Noop";
        payload = { };
      };

      batch = mkDefault (effects: {
        type = "Batch";
        inherit effects;
      });

      randomInt = mkDefault (
        {
          min,
          max,
          onResult,
        }:
        {
          type = "RandomInt";
          inherit min max onResult;
        }
      );

      randomSeed = mkDefault (onResult: {
        type = "RandomInt";
        min = 1;
        max = 2147483646;
        inherit onResult;
      });
    };
  };
}
