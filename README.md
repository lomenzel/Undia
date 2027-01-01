# Undia

Undia is a framework for building applications in pure Nix. Apps are described in a Module similar to a NixOS or Home-Manager configuration. Undia then generates a State Machine and Metadata and passes this to the provided Targets. The targets then build the binaries.

## Status

This is an early, experimental project and APIs are far from stable. The only target that exists for now is QML/Kirigami. Web / Android / iOS / Terminal targets would be great to have in the future

## Getting started

you need a nix installation and the following experimental features:
  - nix-command
  - flakes
  - recursive-nix

### Run an example

```sh
nix run github:lomenzel/Undia#counter
```

### Create your own application

```sh
mkdir my-app && cd my-app
nix flake init -t github:lomenzel/Undia
nix run
```

see `examples` to get inspired how apps are written