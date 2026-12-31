{
  lib,
  undiaTypes,
  undiaRegistry,
  ...
}:
let
  entries = import ./registry.nix { inherit lib undiaTypes undiaRegistry; };
in
{
  options.Effects = lib.mkOption {
    type = lib.types.lazyAttrsOf undiaTypes.effect;
    default = { };
    description = "Available effect constructors and composition combinators";
  };
  options.effectEntries = lib.mkOption {
    type = lib.types.raw;
    internal = true;
    description = "Raw effect registry entries.";
  };

  config.Effects = lib.mapAttrs (_: entry: entry.value) entries;
  config.effectEntries = entries;
}
