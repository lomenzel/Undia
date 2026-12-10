# modules/view/subscriptions/time.nix
{ lib, ... }:
let
  inherit (lib) mkDefault;
in
{
  config.Sub.Time = mkDefault {
    # Calls onTick every intervalMs milliseconds while the subscription is
    # active. The timer restarts whenever the view re-renders this
    # subscription with a different interval.
    every =
      {
        intervalMs,
        onTick,
      }:
      {
        provider = "Time";
        type = "Every";
        inherit intervalMs onTick;
      };
  };
}
