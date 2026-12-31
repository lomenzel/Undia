# modules/view/ui/default.nix
{ lib, ... }:
let
  components = import ./components.nix { inherit lib; };
in
{
  options.UI = lib.mkOption {
    type = lib.types.lazyAttrsOf lib.undiaTypes.function;
    default = { };
    description = "Available UI constructors";
  };

  config.UI = lib.mapAttrs (_: entry: entry.value) components;
}
