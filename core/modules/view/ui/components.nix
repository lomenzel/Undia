{ lib }:
let
  controls = (import ./controls.nix { inherit lib; }).components;
  layout = (import ./layout.nix { inherit lib; }).components;
in
controls // layout
