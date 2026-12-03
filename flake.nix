{
  description = "FreeShow - free presentation software for churches (song lyrics, media, Bibles)";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs =
    { self, nixpkgs }:
    let
      systems = [
        "x86_64-linux"
        "aarch64-linux"
      ];
      forAllSystems = f: nixpkgs.lib.genAttrs systems (system: f nixpkgs.legacyPackages.${system});
    in
    {
      packages = forAllSystems (pkgs: rec {
        freeshow = pkgs.callPackage ./package.nix { };
        default = freeshow;
      });

      apps = forAllSystems (pkgs: rec {
        freeshow = {
          type = "app";
          program = "${self.packages.${pkgs.stdenv.hostPlatform.system}.freeshow}/bin/freeshow";
        };
        default = freeshow;
      });

      overlays.default = final: prev: {
        freeshow = final.callPackage ./package.nix { };
      };

      formatter = forAllSystems (pkgs: pkgs.nixfmt-tree);
    };
}
