{ lib, ... }:
let
  entries = import ./registry.nix { inherit lib; };
in
{
  options.Sub = lib.mkOption {
    type = lib.types.attrsOf (lib.types.attrsOf lib.undiaTypes.function);
    default = { };
    description = "Subscription constructors grouped by provider";
  };

  config.Sub = lib.mapAttrs (_: entry: entry.value) entries;
}
