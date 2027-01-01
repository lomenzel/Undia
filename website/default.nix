{
  pkgs,
  docsApp,
}:
pkgs.stdenvNoCC.mkDerivation {
  pname = "undia-website";
  version = "0.1.0";
  src = ./.;

  installPhase = ''
    runHook preInstall

    mkdir -p $out/data
    cp index.html style.css app.js logo.svg $out/
    sed -E 's/fill="url\(#[^"]*\)"/fill="#000000"/g' logo.svg > $out/favicon.svg
    sed -E 's/fill="url\(#[^"]*\)"/fill="#ffffff"/g' logo.svg > $out/favicon-dark.svg
    cp ${docsApp}/share/doc/nixos/options.json $out/data/app.json

    runHook postInstall
  '';
}
