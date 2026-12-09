# Undia

Undia is a framework for building applications in pure Nix. Apps are described in a Module similar to a NixOS or Home-Manager configuration. Undia then generates a State Machine and Metadata and passes this to the provided Targets. The targets then build the binaries.

## Status

This is an early, experimental project and APIs are far from stable.

## Getting started

Add Undia as a flake input and apply its overlay in your `nixpkgs` configuration:

```nix
{
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    undia.url = "github:lomenzel/Undia";
  };

  outputs = { nixpkgs, undia, ... }:
    let
      system = "x86_64-linux";
      pkgs = import nixpkgs {
        inherit system;
        overlays = [ undia.overlays.default ];
      };
    in
    {
      packages.${system}.default = pkgs.undiaPlatform.buildApplication {
        src = ./src;
      };
    };
}
```

`buildApplication` expects a directory containing an `app.nix` (or a `mainFile` of your choosing). An app module has three parts — `meta`, `init` (initial state + startup effect) and `reactive` (a function of `state` that returns a `view` tree and `subscriptions`). See [`examples/counter`](examples/counter/app.nix) for a complete, runnable app.

### Building with the fork (recommended) vs upstream Nix

Undia's `wechselbalg` backend uses features that require the [nixFork](https://github.com/lomenzel/nix). `buildApplication` detects this automatically:

- **Fork available** (buid exposes `builtins.reify`/`sameFunction`): the app is built directly, no extra setup.
- **Upstream Nix**: it falls back to a compatibility path (`core/platform/upstreamCompat.nix`) that shells out to the pinned nixFork inside a sandboxed build. This requires `recursive-nix` to be enabled for the nix daemon:

  ```nix
  # for example in /etc/nix/nix.conf
  experimental-features = nix-command flakes recursive-nix
  ```

  If your build fails with a message about `recursive-nix` not being enabled, enable it and restart the Nix daemon, or use the fork.

## Try the example

```sh
nix run .#counter        # builds and runs the counter demo
```

see `examples` to get inspired how apps are written