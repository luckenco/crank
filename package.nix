{
  _7zz,
  fetchurl,
  lib,
  stdenvNoCC,
}:

stdenvNoCC.mkDerivation (final: {
  pname = "crank";
  version = "0.1.0";

  src = fetchurl {
    url = "https://github.com/luckenco/crank/releases/download/v${final.version}/Crank-${final.version}-arm64.dmg";
    hash = "sha256-aW31/rVPIeBqte3IkuWKFK9oT7iqaGfyXx9QyQxxn8M=";
  };

  nativeBuildInputs = [ _7zz ];

  sourceRoot = ".";
  dontConfigure = true;
  dontBuild = true;
  dontFixup = true; # Preserve the signed and notarized upstream app bundle.

  installPhase = ''
    runHook preInstall

    mkdir -p "$out/Applications" "$out/bin"
    cp -R Crank.app "$out/Applications/"
    ln -s "$out/Applications/Crank.app/Contents/MacOS/Crank" "$out/bin/crank"

    runHook postInstall
  '';

  meta = {
    description = "Lightweight macOS menu bar utility that keeps your Mac awake";
    homepage = "https://github.com/luckenco/crank";
    mainProgram = "crank";
    platforms = [ "aarch64-darwin" ];
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
  };
})
