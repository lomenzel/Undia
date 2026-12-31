{ lib }:
let
  registry = lib.undiaRegistry;
  storage = import ./storage.nix { inherit lib; };
  time = import ./time.nix { inherit lib; };
in
{
  noop = registry.entry {
    value = {
      type = "Noop";
      payload = { };
    };
    description = "Do nothing.";
    mkDefault = true;
    type = lib.undiaTypes.attrs;
    file = ./registry.nix;
  };

  batch = registry.entry {
    value = effects: {
      type = "Batch";
      inherit effects;
    };
    description = "Combine multiple effects into one batch.";
    mkDefault = true;
    primary = {
      name = "effects";
      type = lib.types.listOf lib.undiaTypes.effect;
      description = "Effects to execute together.";
    };
    file = ./registry.nix;
  };

  randomInt = registry.entry {
    value =
      {
        min,
        max,
        onResult,
      }:
      {
        type = "RandomInt";
        inherit min max onResult;
      };
    description = "Generate a random integer and report it through a callback.";
    mkDefault = true;
    options = {
      min = {
        type = lib.types.int;
        description = "Minimum generated value.";
      };
      max = {
        type = lib.types.int;
        description = "Maximum generated value.";
      };
      onResult = {
        type = lib.undiaTypes.function;
        description = "Callback invoked with the generated integer.";
      };
    };
    file = ./registry.nix;
  };

  randomSeed = registry.entry {
    value = onResult: {
      type = "RandomInt";
      min = 1;
      max = 2147483646;
      inherit onResult;
    };
    description = "Generate a random integer from the default seed range.";
    mkDefault = true;
    primary = {
      name = "onResult";
      type = lib.undiaTypes.function;
      description = "Callback invoked with the generated integer.";
    };
    file = ./registry.nix;
  };

  Storage = storage;
  Time = time;
}
