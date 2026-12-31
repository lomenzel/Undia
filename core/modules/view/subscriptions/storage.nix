{
  lib,
  undiaTypes,
  undiaRegistry,
}:
let
  registry = undiaRegistry;
  entries = {
    onChange = registry.entry {
      value =
        {
          key ? null,
          prefix ? "",
          namespace ? "default",
          emitInitial ? false,
          includeLocal ? false,
          id ? null,
          onChange,
        }:
        {
          provider = "Storage";
          type = "OnChange";
          inherit
            key
            prefix
            namespace
            emitInitial
            includeLocal
            id
            onChange
            ;
        };
      description = "Emit storage changes, optionally starting with the current value.";
      mkDefault = true;
      options = {
        key = {
          type = lib.types.nullOr lib.types.str;
          default = null;
          description = "Only watch this storage key.";
        };
        prefix = {
          type = lib.types.str;
          default = "";
          description = "Only watch keys with this prefix.";
        };
        namespace = {
          type = lib.types.str;
          default = "default";
          description = "Storage namespace to watch.";
        };
        emitInitial = {
          type = lib.types.bool;
          default = false;
          description = "Emit the current value before later changes.";
        };
        includeLocal = {
          type = lib.types.bool;
          default = false;
          description = "Include changes made by the current application.";
        };
        id = {
          type = lib.types.nullOr lib.types.str;
          default = null;
          description = "Optional subscription identifier.";
        };
        onChange = {
          type = undiaTypes.function;
          description = "Callback invoked when the storage changes.";
        };
      };
      file = ./storage.nix;
    };

    watch = registry.entry {
      value =
        {
          key ? null,
          prefix ? "",
          namespace ? "default",
          emitInitial ? true,
          includeLocal ? true,
          id ? null,
          onChange,
        }:
        {
          provider = "Storage";
          type = "OnChange";
          inherit
            key
            prefix
            namespace
            emitInitial
            includeLocal
            id
            onChange
            ;
        };
      description = "Watch storage and emit the initial value by default.";
      mkDefault = true;
      options = {
        key = {
          type = lib.types.nullOr lib.types.str;
          default = null;
          description = "Only watch this storage key.";
        };
        prefix = {
          type = lib.types.str;
          default = "";
          description = "Only watch keys with this prefix.";
        };
        namespace = {
          type = lib.types.str;
          default = "default";
          description = "Storage namespace to watch.";
        };
        emitInitial = {
          type = lib.types.bool;
          default = true;
          description = "Emit the current value before later changes.";
        };
        includeLocal = {
          type = lib.types.bool;
          default = true;
          description = "Include changes made by the current application.";
        };
        id = {
          type = lib.types.nullOr lib.types.str;
          default = null;
          description = "Optional subscription identifier.";
        };
        onChange = {
          type = undiaTypes.function;
          description = "Callback invoked when the storage changes.";
        };
      };
      file = ./storage.nix;
    };
  };
in
registry.group {
  description = "Storage subscription constructors.";
  inherit entries;
  file = ./storage.nix;
}
