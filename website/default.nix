{
  pkgs,
  docsApp,
  screenshots,
  exampleAppNix,
}:
let
  escapedExample = pkgs.lib.escapeXML (builtins.readFile exampleAppNix);
  renderedIndex = pkgs.writeText "index.html" (
    builtins.replaceStrings [ "@EXAMPLE_APP_NIX@" ] [ escapedExample ] (
      builtins.readFile ./index.html
    )
  );
in
pkgs.stdenvNoCC.mkDerivation {
  pname = "undia-website";
  version = "0.1.0";
  src = ./.;

  installPhase = ''
    runHook preInstall

    mkdir -p $out/data $out/assets $out/options
    cp ${renderedIndex} $out/index.html
    cp options/index.html $out/options/index.html
    cp style.css app.js logo.svg $out/
    sed -E 's/fill="url\(#[^"]*\)"/fill="#000000"/g' logo.svg > $out/favicon.svg
    sed -E 's/fill="url\(#[^"]*\)"/fill="#ffffff"/g' logo.svg > $out/favicon-dark.svg
    cp ${docsApp}/share/doc/nixos/options.json $out/data/app.json
    cp ${screenshots}/uebe-pyramide-light.png $out/assets/uebe-pyramide-light.png
    cp ${screenshots}/uebe-pyramide-dark.png $out/assets/uebe-pyramide-dark.png

    runHook postInstall
  '';
}