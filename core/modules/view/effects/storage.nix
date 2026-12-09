{ lib, ... }:
let
  inherit (lib) mkDefault;
in
{
  config.Effects.Storage = mkDefault {
    get =
      {
        key,
        namespace ? "default",
        onResult,
      }:
      {
        type = "StorageGet";
        inherit key namespace onResult;
      };

    set =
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

    remove =
      {
        key,
        namespace ? "default",
        onResult ? null,
      }:
      {
        type = "StorageRemove";
        inherit key namespace onResult;
      };

    list =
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

    clear =
      {
        prefix ? "",
        namespace ? "default",
        onResult ? null,
      }:
      {
        type = "StorageClear";
        inherit prefix namespace onResult;
      };
  };
}
