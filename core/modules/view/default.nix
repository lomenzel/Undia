# modules/view/default.nix
{
  lib,
  config,
  undiaTypes,
  ...
}:
let
  inherit (lib) mkOption types mkDefault;
in
{
  imports = [
    ./effects
    ./subscriptions
    ./ui
  ];

  options = {
    view = mkOption {
      type = undiaTypes.node;
      description = "The evaluated root component tree to be displayed.";
    };
    subscriptions = lib.mkOption {
      type = lib.types.listOf undiaTypes.subscription;
      default = [ ];
      description = "Subscriptions";
    };
  };

  config = {
    view = mkDefault (
      config.UI.Text "Add a ui component to the view option of the reactive module to get started"
    );
  };
}
