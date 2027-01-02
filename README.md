# Undia

**Desktop apps written as Nix modules.**

Undia turns `meta`, `init`, and `reactive` into an Elm-style state machine, compiled to C++ via [wechselbalg](https://github.com/lomenzel/wechselbalg) and rendered natively with Qt/Kirigami. Apps are described as Nix modules, with a configuration style familiar from NixOS and Home-Manager.

Try an example:

```sh
nix run --accept-flake-config github:lomenzel/Undia#counter
```

Prebuilt packages are available from `undia.cachix.org`, so running the examples does not require `recursive-nix`.

## Where things stand

Undia is experimental, and its APIs are still evolving. The QML/Kirigami target is working today; web, Android, iOS, and terminal targets are future possibilities.

**Working today**

- **Pure-Nix state machines → C++20 binaries.** Apps are evaluated with `lib.evalModules` and rendered with Qt6/Kirigami.
- **Deterministic fuzzing.** Built apps exercise their UI handlers through `undia-kirigami-fuzz`.
- **Runtime primitives.** JSON storage, file watching, timers, random integers, and semantic Kirigami components are available.

**Rough edges**

- **Kirigami only until beta / 1.0.** Other targets are later possibilities, not shipped features.
- **Source builds use a compatibility layer.** `recursive-nix` is needed for source builds; you do not replace your system Nix.
- **Early alpha ergonomics.** There is no hot reload yet, and APIs may change freely.

## Build your own

You need Nix with `nix-command`, `flakes`, and `recursive-nix` for source builds.

```sh
mkdir my-app && cd my-app
nix flake init -t github:lomenzel/Undia
nix run
```

The template creates a minimal `src/app.nix`. Check [examples](./examples/) for larger apps and the [option reference](./website/options/index.html) for components, effects, and subscriptions.

[Source on GitHub](https://github.com/lomenzel/Undia) · [Matrix](https://matrix.to/#/#undia:menzel.lol)
