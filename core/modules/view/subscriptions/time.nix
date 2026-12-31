# modules/view/subscriptions/time.nix
{ lib }:
let
  registry = lib.undiaRegistry;
  entries = {
    every = registry.entry {
      value =
        {
          intervalMs,
          onTick,
        }:
        {
          provider = "Time";
          type = "Every";
          inherit intervalMs onTick;
        };
      description = "Call onTick repeatedly while the subscription is active.";
      options = {
        intervalMs = {
          type = lib.types.number;
          description = "Interval between ticks in milliseconds.";
        };
        onTick = {
          type = lib.undiaTypes.function;
          description = "Callback invoked at each interval.";
        };
      };
      file = ./time.nix;
    };
  };
in
registry.group {
  description = "Time subscription constructors.";
  mkDefault = true;
  inherit entries;
  file = ./time.nix;
}
