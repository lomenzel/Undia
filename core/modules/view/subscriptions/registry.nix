{
  lib,
  undiaTypes,
  undiaRegistry,
}:
let
  storage = import ./storage.nix { inherit lib undiaTypes undiaRegistry; };
  time = import ./time.nix { inherit lib undiaTypes undiaRegistry; };
in
{
  Storage = storage;
  Time = time;
}
