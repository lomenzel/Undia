# modules/default.nix
{
  lib,
  config,
  undiaTypes,
  ...
}:
{
  imports = [ ./reactive.nix ];

  options = {
    meta = {
      name = lib.mkOption {
        type = lib.types.str;
        default = "untitled-application";
        description = "Application name, also used as the default title.";
      };
      license = lib.mkOption {
        type = undiaTypes.attrs;
        default = { };
        description = "License metadata for the application.";
      };
      maintainers = lib.mkOption {
        type = lib.types.listOf undiaTypes.attrs;
        default = [ ];
        description = "Maintainer metadata for the application.";
      };
      description = lib.mkOption {
        type = lib.types.str;
        default = "An undia application";
        description = "Human-readable application description.";
      };
      author.name = lib.mkOption {
        type = lib.types.str;
        default = "Anonymous Author";
        description = "Name of the application author.";
      };
      version = lib.mkOption {
        type = lib.types.str;
        default = "0";
        description = "Application version string.";
      };
      title = lib.mkOption {
        type = lib.types.str;
        description = "Display title of the application.";
      };
    };

    init = lib.mkOption {
      type = undiaTypes.function;
      description = "The init function taking in flags and target and returning { state, effect } where effect is defered and a function {config}: effect";
    };

    reactive = lib.mkOption {
      type = lib.types.deferredModuleWith {
        staticModules = [
          ./view
          ./reactive.nix
        ];
      };
      description = "The view module definition.";
    };

  };

  config = {
    reactive = { };
    meta.title = lib.mkDefault config.meta.name;
  };
}
