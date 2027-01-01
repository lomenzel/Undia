{
  src,
  mainFile,
  target,
  extraTargets ? { },
  extraInputs ? { },
  extraOverlays ? [ ],
  nixFork,
  nixpkgs,
  pkgs,
  wechselbalg,
  inputs,
  self,
  buildApplication,
  ...
}:
let
  ir = pkgs.undiaPlatform.mkUndiaIR {
    modules = [ "${src}/${mainFile}" ];
    specialArgs = { inherit pkgs; };
  };
  inherit (pkgs) lib;

  collectInputs =
    prefix: inputs:
    lib.concatStringsSep "" (
      map ({ name, path }: " --override-input ${name} path:${path} ") (collectInputs' prefix inputs { })
    );

  collectInputs' =
    prefix: inputs: visitedPaths:
    lib.flatten (
      map (
        { name, value }:
        let
          path = if builtins.hasAttr "outPath" value then toString value.outPath else toString value;
        in
        if (builtins.hasAttr (builtins.unsafeDiscardStringContext path) visitedPaths) then
          [ ]
        else
          [
            {
              name = "${prefix}/${name}";
              inherit path;
            }
          ]
          ++ (lib.optional (builtins.hasAttr "inputs" value) (
            collectInputs' "${prefix}/${name}" value.inputs (
              visitedPaths // { ${builtins.unsafeDiscardStringContext path} = true; }
            )
          ))
      ) (lib.attrsToList (lib.removeAttrs inputs [ "self" ]))
    );

  # Format inputs for generated flake.nix
  extraInputsLines = lib.concatStringsSep "\n" (
    lib.mapAttrsToList (name: input: "        ${name}.url = \"path:${input.outPath}\";") extraInputs
  );

  extraInputsArgList = lib.concatStringsSep ", " (lib.attrNames extraInputs);

  extraOverlaysLines = lib.concatStringsSep "\n              " extraOverlays;

  extraInputsOverrides = lib.concatStringsSep " " (
    lib.mapAttrsToList (name: input: collectInputs name (input.inputs or { })) extraInputs
  );

  flake = pkgs.writeText "flake.nix" ''
        {
          inputs = {
            nixpkgs.url = "path:${nixpkgs.outPath}";
            core.url = "path:${self.outPath}";
            target.url = "path:${target.input.outPath}";
    ${extraInputsLines}
          };
          outputs = { self, nixpkgs, core, target, ${extraInputsArgList}${
            lib.optionalString (extraInputsArgList != "") ","
          } ... }:
            let
              pkgs = import nixpkgs {
                system = "${pkgs.stdenv.buildPlatform.system}";
                overlays = [
                  ${extraOverlaysLines}
                  core.overlays.default
                  ${pkgs.lib.optionalString (
                    self.outPath != target.input.outPath
                  ) "target.overlays.default"}
                ];
              };
            in
            {
              packages.${pkgs.stdenv.buildPlatform.system}.default = pkgs.undiaPlatform.buildApplication {
                src =  ./src;
                mainFile = "${mainFile}";
                target = pkgs.undiaPlatform.targets.${target.name};
              };
            };
        }
  '';
  installPhase = passthru: ''
    export HOME=$(mktemp -d)
    mkdir sub
    cp ${flake} sub/flake.nix
    cp -r ${src} sub/src
    cd sub

    echo "==================== [DEBUG] GENERATED sub/flake.nix ===================="
    cat flake.nix
    echo "=========================================================================="

    NIX_BIN="${nixFork.packages.${pkgs.stdenv.buildPlatform.system}.default}/bin/nix"
    COMMON_FLAGS="--offline --extra-experimental-features 'flakes nix-command pipe-operators ast-introspection' --option flake-registry \"\" ${collectInputs "core" inputs} ${collectInputs "target" target.input.inputs} ${extraInputsOverrides}"

    eval "$NIX_BIN build -L .#default${passthru} $COMMON_FLAGS"

    ls -lah
    # ./result is a symlink to the store: copy the tree it points at, not the link
    cp -rL ./result $out
  '';
in
pkgs.stdenv.mkDerivation {
  pname = ir.meta.name;
  version = "${ir.meta.version}-upstreamCompat-${target.name}";
  dontUnpack = true;
  installPhase = installPhase "";
  passthru = {
    extraTargets = builtins.mapAttrs (
      _: t:
      buildApplication {
        inherit
          src
          mainFile
          extraInputs
          extraOverlays
          ;
        target = t;

      }
    ) extraTargets;
  }
  // (builtins.listToAttrs (
    builtins.map (passthru: {
      name = passthru;
      value = pkgs.stdenv.mkDerivation {
        pname = ir.meta.name + "-passthru-${passthru}";
        version = "${ir.meta.version}-upstreamCompat-${target.name}";
        dontUnpack = true;
        installPhase = installPhase ".${passthru}";
        dontFixup = true;
        requiredSystemFeatures = [ "recursive-nix" ];
      };
    }) (target.requiredPassthrus or [ ])
  ));
  dontFixup = true;
  requiredSystemFeatures = [ "recursive-nix" ];
}
