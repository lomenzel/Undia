# modules/view/effects/time.nix
{
  lib,
  undiaTypes,
  undiaRegistry,
}:
let
  registry = undiaRegistry;
  entries = {
    after = registry.entry {
      value =
        {
          delayMs,
          onResult,
        }:
        {
          type = "TimeAfter";
          inherit delayMs onResult;
        };
      description = "Call onResult once after a delay.";
      options = {
        delayMs = {
          type = lib.types.number;
          description = "Delay in milliseconds.";
        };
        onResult = {
          type = undiaTypes.function;
          description = "Callback invoked after the delay.";
        };
      };
      file = ./time.nix;
    };
  };
in
registry.group {
  description = "Time effect constructors.";
  mkDefault = true;
  inherit entries;
  file = ./time.nix;
}
