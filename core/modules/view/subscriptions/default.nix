{ lib, ... }:
let
  inherit (lib) mkOption types;
in
{
  imports = [
    ./storage.nix
  ];

  options = {

    Sub = mkOption {
      type = types.attrsOf (types.attrsOf types.raw);
      default = { };
      description = "Subscription constructors grouped by provider";
    };
  };
}
