# modules/view/ui/default.nix
{
  lib,
  undiaTypes,
  undiaRegistry,
  ...
}:
let
  controls = (import ./controls.nix { inherit lib undiaTypes undiaRegistry; }).components;
  layout = (import ./layout.nix { inherit lib undiaTypes undiaRegistry; }).components;
  components = controls // layout;
in
{
  options.UI = lib.mkOption {
    type = lib.types.lazyAttrsOf undiaTypes.function;
    default = { };
    description = "Available UI constructors";
  };
  options.uiComponents = lib.mkOption {
    type = lib.types.raw;
    internal = true;
    description = "Raw UI registry entries.";
  };

  config.UI = lib.mapAttrs (_: entry: entry.value) components;
  config.uiComponents = components;
}
