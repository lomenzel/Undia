{
  lib,
  undiaTypes,
  undiaRegistry,
}:
let
  registry = undiaRegistry;
  entries = {
    get = registry.entry {
      value =
        {
          key,
          namespace ? "default",
          onResult,
        }:
        {
          type = "StorageGet";
          inherit key namespace onResult;
        };
      description = "Read a value from storage.";
      options = {
        key = {
          type = lib.types.str;
          description = "Storage key.";
        };
        namespace = {
          type = lib.types.str;
          default = "default";
          description = "Storage namespace.";
        };
        onResult = {
          type = undiaTypes.function;
          description = "Callback invoked with the stored value.";
        };
      };
      file = ./storage.nix;
    };

    set = registry.entry {
      value =
        {
          key,
          value,
          namespace ? "default",
          onResult ? null,
        }:
        {
          type = "StorageSet";
          inherit
            key
            value
            namespace
            onResult
            ;
        };
      description = "Write a value to storage.";
      options = {
        key = {
          type = lib.types.str;
          description = "Storage key.";
        };
        value = {
          type = lib.types.anything;
          description = "Value to store.";
        };
        namespace = {
          type = lib.types.str;
          default = "default";
          description = "Storage namespace.";
        };
        onResult = {
          type = lib.types.nullOr undiaTypes.function;
          default = null;
          description = "Optional callback invoked after the write.";
        };
      };
      file = ./storage.nix;
    };

    remove = registry.entry {
      value =
        {
          key,
          namespace ? "default",
          onResult ? null,
        }:
        {
          type = "StorageRemove";
          inherit key namespace onResult;
        };
      description = "Remove a value from storage.";
      options = {
        key = {
          type = lib.types.str;
          description = "Storage key.";
        };
        namespace = {
          type = lib.types.str;
          default = "default";
          description = "Storage namespace.";
        };
        onResult = {
          type = lib.types.nullOr undiaTypes.function;
          default = null;
          description = "Optional callback invoked after the removal.";
        };
      };
      file = ./storage.nix;
    };

    list = registry.entry {
      value =
        {
          prefix ? "",
          namespace ? "default",
          includeValues ? false,
          onResult,
        }:
        {
          type = "StorageList";
          inherit
            prefix
            namespace
            includeValues
            onResult
            ;
        };
      description = "List storage keys, optionally including values.";
      options = {
        prefix = {
          type = lib.types.str;
          default = "";
          description = "Only list keys with this prefix.";
        };
        namespace = {
          type = lib.types.str;
          default = "default";
          description = "Storage namespace.";
        };
        includeValues = {
          type = lib.types.bool;
          default = false;
          description = "Include stored values in the result.";
        };
        onResult = {
          type = undiaTypes.function;
          description = "Callback invoked with the listed entries.";
        };
      };
      file = ./storage.nix;
    };

    clear = registry.entry {
      value =
        {
          prefix ? "",
          namespace ? "default",
          onResult ? null,
        }:
        {
          type = "StorageClear";
          inherit prefix namespace onResult;
        };
      description = "Clear storage entries matching a prefix.";
      options = {
        prefix = {
          type = lib.types.str;
          default = "";
          description = "Only clear keys with this prefix.";
        };
        namespace = {
          type = lib.types.str;
          default = "default";
          description = "Storage namespace.";
        };
        onResult = {
          type = lib.types.nullOr undiaTypes.function;
          default = null;
          description = "Optional callback invoked after clearing.";
        };
      };
      file = ./storage.nix;
    };
  };
in
registry.group {
  description = "Storage effect constructors.";
  mkDefault = true;
  inherit entries;
  file = ./storage.nix;
}
