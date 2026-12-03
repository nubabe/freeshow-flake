{
  lib,
  stdenv,
  appimageTools,
  fetchurl,
  imagemagick,
}:

let
  pname = "freeshow";
  version = "1.6.7";

  sources = {
    x86_64-linux = {
      arch = "x86_64";
      hash = "sha256-vGogtv8JddR1MhXzCko/MFzSdHO9sObwKlamMQZMNe8=";
    };
    aarch64-linux = {
      arch = "arm64";
      hash = "sha256-/sRLRwHAXBA75V6wRSOWpbIRUWPCOkh6QteNRz0PRX0=";
    };
  };

  source =
    sources.${stdenv.hostPlatform.system}
      or (throw "freeshow: unsupported system ${stdenv.hostPlatform.system}");

  src = fetchurl {
    url = "https://github.com/ChurchApps/FreeShow/releases/download/v${version}/FreeShow-${version}-${source.arch}.AppImage";
    inherit (source) hash;
  };

  appimageContents = appimageTools.extract { inherit pname version src; };
in
appimageTools.wrapType2 {
  inherit pname version src;

  extraPkgs =
    pkgs: with pkgs; [
      # Runtime deps the upstream .deb declares (libltc, avahi, fontconfig, uuid-runtime).
      libltc
      avahi
      fontconfig
      util-linux

      # VA-API hardware video decode. libva loads drivers from /run/opengl-driver/lib/dri,
      # i.e. whatever hardware.graphics.extraPackages provides on the host.
      libva
      # FreeShow's GPU health check only scans FHS paths like /usr/lib/dri for
      # *_drv_video.so, so expose the host's driver dir there too.
      (runCommand "freeshow-dri-link" { } ''
        mkdir -p $out/lib
        ln -s /run/opengl-driver/lib/dri $out/lib/dri
      '')
    ];

  extraInstallCommands = ''
    # Desktop entry
    install -Dm444 ${appimageContents}/freeshow.desktop -t $out/share/applications
    substituteInPlace $out/share/applications/freeshow.desktop \
      --replace-fail 'Exec=AppRun --no-sandbox %U' 'Exec=freeshow --no-sandbox %U'

    # Icons: upstream ships only 512x512, derive the common hicolor sizes from it.
    icon=${appimageContents}/usr/share/icons/hicolor/512x512/apps/freeshow.png
    install -Dm444 $icon $out/share/icons/hicolor/512x512/apps/freeshow.png
    install -Dm444 $icon $out/share/pixmaps/freeshow.png
    for size in 16 24 32 48 64 128 256; do
      mkdir -p $out/share/icons/hicolor/''${size}x''${size}/apps
      ${lib.getExe imagemagick} $icon -resize ''${size}x''${size} \
        $out/share/icons/hicolor/''${size}x''${size}/apps/freeshow.png
    done
  '';

  meta = {
    description = "Free and open-source presentation software for song lyrics, media, Bibles and more";
    homepage = "https://freeshow.app";
    downloadPage = "https://github.com/ChurchApps/FreeShow/releases";
    changelog = "https://github.com/ChurchApps/FreeShow/releases/tag/v${version}";
    license = lib.licenses.gpl3Only;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    platforms = builtins.attrNames sources;
    mainProgram = "freeshow";
  };
}
