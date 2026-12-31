{ lib }:
let
  storage = import ./storage.nix { inherit lib; };
  time = import ./time.nix { inherit lib; };
in
{
  Storage = storage;
  Time = time;
}
