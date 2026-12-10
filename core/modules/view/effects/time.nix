# modules/view/effects/time.nix
{ lib, ... }:
let
  inherit (lib) mkDefault;
in
{
  config.Effects.Time = mkDefault {
    # Calls onResult once, delayMs milliseconds after the effect runs.
    after =
      {
        delayMs,
        onResult,
      }:
      {
        type = "TimeAfter";
        inherit delayMs onResult;
      };
  };
}
