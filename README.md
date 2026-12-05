# freeshow-flake

Nix flake for [FreeShow](https://freeshow.app), free and open-source presentation software for song lyrics, media and Bibles.

It wraps the official [release AppImage](https://github.com/ChurchApps/FreeShow/releases) with `appimageTools` and installs the desktop entry and icons. Upstream prebuilt binaries are used, not a source build.

Supported systems: `x86_64-linux`, `aarch64-linux`.

## Usage

Run without installing:

```sh
nix run github:nubabe/freeshow-flake
```

### NixOS

```nix
# flake.nix
{
  inputs.freeshow.url = "github:nubabe/freeshow-flake";

  outputs = { nixpkgs, freeshow, ... }: {
    nixosConfigurations.myhost = nixpkgs.lib.nixosSystem {
      modules = [
        ({ pkgs, ... }: {
          environment.systemPackages = [ freeshow.packages.${pkgs.stdenv.hostPlatform.system}.default ];
        })
      ];
    };
  };
}
```

Home Manager works the same way with `home.packages`. There is also an overlay, `overlays.default`, which adds `pkgs.freeshow`.

`programs.appimage` is not needed: the AppImage is extracted at build time.

## Hardware video decoding

FreeShow decodes video through VA-API. The driver comes from your NixOS config, for example on Intel:

```nix
hardware.graphics.extraPackages = [ pkgs.intel-media-driver ];
```

The package differs from the upstream AppImage in two ways to make this work:

- `libva` is added to the sandbox, and the host's `/run/opengl-driver/lib/dri` is linked to `/usr/lib/dri`, where FreeShow looks for drivers.
- The bundled `@sentry/electron` is patched (`asar-replace.js`). Its renderer-ANR integration calls `app.commandLine.appendSwitch('enable-features', …)` after FreeShow does, which replaces FreeShow's VA-API features, so upstream builds always decode on the CPU and show a "Hardware video decoding is unavailable" warning. The patch makes Sentry add its feature to the existing list instead.

If a new release changes that Sentry code, the patch fails and the build stops, so the auto-update job won't push a version without it.

## Wayland

FreeShow runs on XWayland by default. Like the Electron apps in nixpkgs, it runs natively on Wayland when `NIXOS_OZONE_WL=1` is set and `WAYLAND_DISPLAY` is present:

```nix
environment.sessionVariables.NIXOS_OZONE_WL = "1";
```

On native Wayland, apps can't position their own windows, so FreeShow can't move an output window to the screen chosen in its settings. The compositor places it instead. Use a compositor window rule to send it to the right screen (the window title is the output's name, `Output` by default), or start FreeShow with `freeshow --ozone-platform=x11` to keep only FreeShow on XWayland.

## Updating

A daily GitHub Action (`.github/workflows/update.yml`) checks for new stable releases, updates `package.nix`, builds and pushes. It can also be run manually from the Actions tab. To update by hand:

1. Set `version` in `package.nix`.
2. Get the new hashes:
   ```sh
   nix store prefetch-file https://github.com/ChurchApps/FreeShow/releases/download/v<version>/FreeShow-<version>-x86_64.AppImage
   nix store prefetch-file https://github.com/ChurchApps/FreeShow/releases/download/v<version>/FreeShow-<version>-arm64.AppImage
   ```
3. `nix build` and commit.

## License

FreeShow is GPL-3.0, by [ChurchApps](https://github.com/ChurchApps/FreeShow). This flake is not affiliated with upstream.
