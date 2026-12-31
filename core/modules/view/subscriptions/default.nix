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
  options.Sub = lib.mkOption {
    type = lib.types.attrsOf (lib.types.attrsOf undiaTypes.function);
    default = { };
    description = "Subscription constructors grouped by provider";
  };
  options.subscriptionEntries = lib.mkOption {
    type = lib.types.raw;
    internal = true;
    description = "Raw subscription registry entries.";
  };

  config.Sub = lib.mapAttrs (_: entry: entry.value) entries;
  config.subscriptionEntries = entries;
}
