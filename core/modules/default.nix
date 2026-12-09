# modules/default.nix
{
  lib,
  config,
  ...
}:
{

  options = {
    meta = {
      name = lib.mkOption {
        type = lib.types.str;
        default = "untitled-application";
      };
      license = lib.mkOption {
        type = lib.types.raw;
        default = { };
      };
      maintainers = lib.mkOption {
        type = lib.types.listOf lib.types.raw;
        default = [ ];
      };
      description = lib.mkOption {
        type = lib.types.str;
        default = "An undia application";
      };
      author.name = lib.mkOption {
        type = lib.types.str;
        default = "Anonymous Author";
      };
      version = lib.mkOption {
        type = lib.types.str;
        default = "0";
      };
      title = lib.mkOption {
        type = lib.types.str;
      };
    };

    init = lib.mkOption {
      type = lib.types.raw;
      description = "The init function taking in flags and target and returning { state, effect } where effect is defered and a function {config}: effect";
    };

    reactive = lib.mkOption {
      type = lib.types.deferredModule;
      description = "The view module definition.";
    };

  };

  config = {
    reactive = { ... }: {
      imports = [ ./view ];
    };

    meta.title = lib.mkDefault config.meta.name;
  };
}
