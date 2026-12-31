{ lib }:
let
  specType = spec: if builtins.isAttrs spec && spec ? type then spec.type else spec;

  mkDocOption =
    spec:
    lib.mkOption {
      type = specType spec;
    }
    // lib.optionalAttrs (builtins.isAttrs spec && spec ? description) {
      description = spec.description;
    }
    // lib.optionalAttrs (builtins.isAttrs spec && spec ? default) {
      default = spec.default;
    };

  flatten =
    options:
    let
      go =
        opts:
        lib.foldl' (
          acc:
          { name, value }:
          if name == "_module" then
            acc
          else if lib.options.isOption value then
            acc // { ${lib.concatStringsSep "." value.loc} = value; }
          else if builtins.isAttrs value then
            acc // go value
          else
            acc
        ) { } (lib.mapAttrsToList (name: value: { inherit name value; }) opts);
    in
    go options;

  evalOptions =
    {
      prefix,
      options,
      file ? "<unknown-file>",
    }:
    let
      evaluated = lib.evalModules {
        modules = [
          {
            _file = file;
            inherit options;
          }
          {
            config._module.check = false;
          }
        ];
        inherit prefix;
      };
    in
    flatten evaluated.options;

  docEntry =
    prefix: name: entry:
    let
      constructor = evalOptions {
        inherit prefix;
        file = entry.file;
        options = {
          ${name} =
            lib.mkOption {
              type = entry.type;
            }
            // lib.optionalAttrs (entry ? description) {
              description = entry.description;
            };
        };
      };

      parameters =
        let
          options = entry.options or { };
        in
        if options == { } then
          { }
        else
          evalOptions {
            prefix = prefix ++ [ name ];
            file = entry.file;
            options = lib.mapAttrs (_: spec: mkDocOption spec) options;
          };

      primary =
        let
          value = entry.primary or null;
        in
        if value == null then
          { }
        else
          evalOptions {
            prefix = prefix ++ [ name ];
            file = entry.file;
            options = {
              ${value.name} = mkDocOption value;
            };
          };

      children =
        let
          entries = entry.children or { };
        in
        if entries == { } then { } else docEntries (prefix ++ [ name ]) entries;
    in
    constructor // parameters // primary // children;

  docEntries =
    prefix: entries:
    lib.foldl' (acc: name: acc // docEntry prefix name entries.${name}) { } (
      builtins.attrNames entries
    );
in
{
  inherit docEntries;
}
