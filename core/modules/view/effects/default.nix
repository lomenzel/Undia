{ lib, ... }:
let
  entries = import ./registry.nix { inherit lib; };
in
{
  options.Effects = lib.mkOption {
    type = lib.types.lazyAttrsOf lib.undiaTypes.effect;
    default = { };
    description = "Available effect constructors and composition combinators";
  };

  config.Effects = lib.mapAttrs (_: entry: entry.value) entries;
}
