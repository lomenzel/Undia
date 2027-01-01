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
    cp index.html style.css app.js $out/
    cp ${docsApp}/share/doc/nixos/options.json $out/data/app.json

    runHook postInstall
  '';
}
