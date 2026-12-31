{
  lib,
  undiaTypes,
  undiaRegistry,
}:
let
  mkComponent = import ./mkComponent.nix { inherit lib; };
  registry = undiaRegistry;
in
{
  component =
    {
      description,
      primaryDescription ? null,
      primaryName ? "primary",
      file ? "<unknown-file>",
      ...
    }@args:
    let
      args' = builtins.removeAttrs args [
        "description"
        "primaryDescription"
        "primaryName"
        "file"
      ];
      primary =
        if primaryDescription == null then
          null
        else
          {
            name = primaryName;
            type = args.primary;
            description = primaryDescription;
          };
    in
    registry.entry {
      value = mkComponent args';
      options = args.options or { };
      inherit description primary file;
      type = undiaTypes.function;
    };
}
