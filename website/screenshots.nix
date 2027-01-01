{
  pkgs,
  uebe-pyramide,
}:
let
  mkEnvelope =
    key: value: updatedAtMs:
    pkgs.writeText "undia-entry.json" (
      builtins.toJSON {
        format = "undia-storage-v1";
        inherit key updatedAtMs value;
        namespace = "default";
      }
    );

  beethovenSession = {
    version = 1;
    id = "s-beethoven";
    name = "Beethoven – Sonate Nr. 14";
    phase = "playing";
    startBar = 1;
    endBar = 16;
    maxLen = 16;
    limitMaxLen = false;
    totalSections = 136;
    done = {
      "1"."1" = true;
      "2"."2" = true;
      "3"."3" = true;
      "4"."4" = true;
      "5"."5" = true;
      "6"."6" = true;
    };
    doneCount = 6;
    maxLenDone = 1;
    available = [
      {
        l = 8;
        r = 8;
      }
      {
        l = 9;
        r = 9;
      }
      {
        l = 10;
        r = 10;
      }
      {
        l = 11;
        r = 11;
      }
      {
        l = 12;
        r = 12;
      }
      {
        l = 13;
        r = 13;
      }
      {
        l = 14;
        r = 14;
      }
      {
        l = 15;
        r = 15;
      }
      {
        l = 16;
        r = 16;
      }
      {
        l = 1;
        r = 2;
      }
      {
        l = 2;
        r = 3;
      }
      {
        l = 3;
        r = 4;
      }
      {
        l = 4;
        r = 5;
      }
      {
        l = 5;
        r = 6;
      }
    ];
    current = {
      l = 7;
      r = 7;
    };
    recent = [
      {
        l = 6;
        r = 6;
      }
      {
        l = 5;
        r = 5;
      }
      {
        l = 2;
        r = 2;
      }
    ];
    undoHistory = [
      {
        current = {
          l = 6;
          r = 6;
        };
        available = [ ];
        done = { };
        doneCount = 5;
        maxLenDone = 1;
        recent = [ ];
        phase = "playing";
        message = "";
      }
    ];
    message = "Takt 6 erledigt. Neu freigeschaltet: Takte 5–6.";
    elapsedSec = 285;
    sizeBias = 25;
    focusStrength = 3;
    focusLow = 7;
    focusHigh = 12;
  };

  chopinSession = {
    version = 1;
    id = "s-chopin";
    name = "Chopin – Ballade Nr. 1";
    phase = "playing";
    startBar = 1;
    endBar = 16;
    maxLen = 16;
    limitMaxLen = false;
    totalSections = 136;
    done = { };
    doneCount = 51;
    maxLenDone = 4;
    available = [ ];
    current = {
      l = 4;
      r = 7;
    };
    recent = [ ];
    undoHistory = [ ];
    message = "";
    elapsedSec = 1420;
    sizeBias = 0;
    focusStrength = 0;
    focusLow = 1;
    focusHigh = 16;
  };

  bachSession = {
    version = 1;
    id = "s-bach";
    name = "Bach – Invention Nr. 1";
    phase = "playing";
    startBar = 1;
    endBar = 16;
    maxLen = 16;
    limitMaxLen = false;
    totalSections = 136;
    done = { };
    doneCount = 12;
    maxLenDone = 2;
    available = [ ];
    current = {
      l = 3;
      r = 4;
    };
    recent = [ ];
    undoHistory = [ ];
    message = "";
    elapsedSec = 410;
    sizeBias = 0;
    focusStrength = 0;
    focusLow = 1;
    focusHigh = 16;
  };

  seededEntries = {
    "session_beethoven.json" = mkEnvelope "session:s-beethoven" beethovenSession 1767200003000;
    "session_chopin.json" = mkEnvelope "session:s-chopin" chopinSession 1767200002000;
    "session_bach.json" = mkEnvelope "session:s-bach" bachSession 1767200001000;
    "meta_active.json" = mkEnvelope "meta:activeSessionId" "s-beethoven" 1767200003000;
  };

  fontconfig = pkgs.writeText "fonts.conf" ''
    <?xml version="1.0"?>
    <!DOCTYPE fontconfig SYSTEM "fonts.dtd">
    <fontconfig>
      <dir>${pkgs.noto-fonts}/share/fonts</dir>
      <dir>${pkgs.dejavu_fonts}/share/fonts</dir>
      <alias>
        <family>sans-serif</family>
        <prefer><family>Noto Sans</family></prefer>
      </alias>
      <alias>
        <family>serif</family>
        <prefer><family>Noto Sans</family></prefer>
      </alias>
      <alias>
        <family>monospace</family>
        <prefer><family>DejaVu Sans Mono</family></prefer>
      </alias>
    </fontconfig>
  '';

  kdeglobalsLight = pkgs.writeText "kdeglobals-light" ''
    ${builtins.readFile "${pkgs.kdePackages.breeze}/share/color-schemes/BreezeLight.colors"}

    [Icons]
    Theme=breeze
  '';

  kdeglobalsDark = pkgs.writeText "kdeglobals-dark" ''
    ${builtins.readFile "${pkgs.kdePackages.breeze}/share/color-schemes/BreezeDark.colors"}

    [Icons]
    Theme=breeze-dark
  '';

  renderTheme = theme: kdeglobals: ''
    tmp=$(mktemp -d)
    mkdir -p "$tmp/home" "$tmp/config" "$tmp/cache" "$tmp/runtime" "$tmp/storage/default"
    chmod 700 "$tmp/runtime"
    cp ${kdeglobals} "$tmp/config/kdeglobals"
    ${pkgs.lib.concatStringsSep "\n" (
      pkgs.lib.mapAttrsToList (name: file: "cp ${file} \"$tmp/storage/default/${name}\"") seededEntries
    )}

    HOME="$tmp/home" \
    XDG_CONFIG_HOME="$tmp/config" \
    XDG_CACHE_HOME="$tmp/cache" \
    XDG_RUNTIME_DIR="$tmp/runtime" \
    XDG_DATA_DIRS="${pkgs.kdePackages.breeze-icons}/share:${pkgs.kdePackages.breeze}/share" \
    FONTCONFIG_FILE="${fontconfig}" \
    QT_QPA_PLATFORM=offscreen \
    QT_QUICK_BACKEND=software \
    QT_QUICK_CONTROLS_STYLE=org.kde.desktop \
    UNDIA_STORAGE_DIR="$tmp/storage" \
    LC_ALL=C.UTF-8 \
      ${uebe-pyramide}/bin/uebe-pyramide \
        --theme ${theme} \
        --width 760 \
        --height 880 \
        --wait-ms 450 \
        --screenshot "$out/uebe-pyramide-${theme}.png"

    rm -rf "$tmp"
  '';
in
pkgs.runCommand "undia-screenshots" { } ''
  set -e
  mkdir -p "$out"
  ${renderTheme "light" kdeglobalsLight}
  ${renderTheme "dark" kdeglobalsDark}
''
