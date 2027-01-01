{
  lib,
  pkgs,
  self,
  ...
}:
let
  # 1. The heavy framework engine (evalModules & module machinery)
  # Rebuilds ONLY when Undia core changes, NEVER on app changes!
  coreLib =
    (lib.mkCppLibrary {
      value = {
        _reactive =
          reactive: state:
          let
            cfg =
              (lib.evalModules {
                modules = [ reactive ];
                specialArgs = {
                  inherit state;
                };
              }).config;

          in
          {
            inherit (cfg)
              view
              subscriptions
              ;
            resolveEffect = effect: if builtins.isFunction effect then effect { config = cfg; } else effect;
          };
      };
      namespace = "UndiaCore";
      compileBatchSize = 10000;
      chunkSize = 10000;
    }).mkDerivation
      pkgs;

  # 2. The Qt/Kirigami runtime binary (completely independent of any app.nix!)
  kirigamiRuntime = pkgs.stdenv.mkDerivation {
    pname = "undia-kirigami-runtime";
    version = "0.1.0";
    src = ./runtime;

    nativeBuildInputs = with pkgs; [
      cmake
      ninja
      qt6.wrapQtAppsHook
    ];

    buildInputs = with pkgs; [
      qt6.qtbase
      qt6.qtdeclarative
      kdePackages.kirigami
      kdePackages.qqc2-desktop-style
      kdePackages.breeze
      kdePackages.breeze-icons
      kdePackages.plasma-integration
      wasmtime
    ];

    postPatch = ''
      mkdir -p include
      cp ${pkgs.writeText "wechselbalg.hpp" lib.cppRuntime} include/wechselbalg.hpp
    '';

    preConfigure = ''
      coreArchive=$(find ${coreLib}/lib -maxdepth 1 -name '*.a' | head -n 1)
      test -n "$coreArchive" || { echo "no .a archive in ${coreLib}/lib"; exit 1; }

      cmakeFlagsArray+=(
        "-DUNDIA_CORE_ARCHIVE=$coreArchive"
        "-DUNDIA_APP_NAME=undia-kirigami-runtime"
        "-DCMAKE_EXE_LINKER_FLAGS=-lwasmtime"
      )
    '';
  };
in
{
  input = self;
  name = "kirigami";

  requiredPassthrus = [
    "runtime"
    "appLib"
  ];

  buildApplication =
    ir:
    let
      pname = ir.meta.name;

      # 3. The lightweight app definitions (meta, init, reactive) as a .so
      # Rebuilds quickly when user changes app.nix
      appLib =
        (lib.mkCppLibrary {
          value = ir;
          namespace = "UndiaApp";
          compileBatchSize = 5;
          chunkSize = 5;
          shared = true;
        }).mkDerivation
          pkgs;
    in
    pkgs.stdenvNoCC.mkDerivation {
      inherit pname;
      version = ir.meta.version;
      dontUnpack = true;
      dontBuild = true;
      doCheck = true;

      nativeBuildInputs = [ pkgs.makeWrapper ];

      checkPhase = ''
        runHook preCheck

        appSo=$(find ${appLib}/lib -maxdepth 1 -name '*.so' | head -n 1)
        test -n "$appSo" || { echo "no .so library in ${appLib}/lib"; exit 1; }

        tmpStorage=$(mktemp -d)
        UNDIA_APP_LIB="$appSo" \
        UNDIA_STORAGE_DIR="$tmpStorage" \
        QT_QPA_PLATFORM=offscreen \
        LC_ALL=C.UTF-8 \
          ${kirigamiRuntime}/bin/undia-kirigami-fuzz --steps 50 --seed 42

        runHook postCheck
      '';

      installPhase = ''
        appSo=$(find ${appLib}/lib -maxdepth 1 -name '*.so' | head -n 1)
        test -n "$appSo" || { echo "no .so library in ${appLib}/lib"; exit 1; }

        mkdir -p $out/bin
        makeWrapper ${kirigamiRuntime}/bin/undia-kirigami-runtime "$out/bin/${pname}" \
          --set UNDIA_APP_LIB "$appSo"
      '';

      passthru.runtime = kirigamiRuntime;
      passthru.appLib = appLib;
      meta.mainProgram = pname;
    };
}
