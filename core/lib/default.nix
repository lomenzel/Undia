{ lib, ... }:
let
  singleOptionType =
    {
      name,
      description,
      check,
    }:
    lib.mkOptionType {
      inherit name description check;
      descriptionClass = "noun";
      merge = lib.mergeOneOption;
    };

  undiaTypes = {
    function = singleOptionType {
      name = "function";
      description = "function";
      check = builtins.isFunction;
    };
    attrs = singleOptionType {
      name = "attribute set";
      description = "attribute set";
      check = builtins.isAttrs;
    };
    transition = singleOptionType {
      name = "transition";
      description = "transition function, state/effect record, or null";
      check =
        value: value == null || builtins.isFunction value || (builtins.isAttrs value && value ? state);
    };
    effect = singleOptionType {
      name = "effect constructor";
      description = "effect constructor or effect group";
      check = value: builtins.isFunction value || builtins.isAttrs value;
    };
    node = singleOptionType {
      name = "view node";
      description = "view node";
      check = builtins.isAttrs;
    };
    subscription = singleOptionType {
      name = "subscription";
      description = "subscription";
      check = builtins.isAttrs;
    };
  };

  undiaRegistry = {
    entry =
      {
        value,
        description,
        type ? undiaTypes.function,
        options ? { },
        primary ? null,
        children ? { },
        file ? "<unknown-file>",
        mkDefault ? false,
      }:
      {
        value = if mkDefault then lib.mkDefault value else value;
        inherit
          description
          type
          options
          primary
          children
          file
          ;
      };
    group =
      {
        description,
        entries,
        file ? "<unknown-file>",
        mkDefault ? false,
      }:
      let
        value = lib.mapAttrs (_: entry: entry.value) entries;
      in
      {
        value = if mkDefault then lib.mkDefault value else value;
        inherit description entries file;
        type = undiaTypes.attrs;
        options = { };
        primary = null;
        children = entries;
      };
  };
in
{
  inherit undiaTypes undiaRegistry;

  mkUndiaIR =
    {
      modules,
      specialArgs ? { },
      ...
    }:
    let
      ir =
        (lib.evalModules {
          inherit specialArgs;
          modules = modules ++ [
            ../modules/default.nix
          ];
        }).config;
    in
    {
      inherit (ir)
        meta
        init
        reactive
        ;
    };
}
