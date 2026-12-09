{ lib, ... }:
let
  inherit (lib) mkDefault;
in
{
  config.Sub.Storage = {
    onChange = mkDefault (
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
      }
    );

    watch = mkDefault (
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
      }
    );
  };
}
