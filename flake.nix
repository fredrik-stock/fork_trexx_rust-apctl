{
  description = "apctl, a controller for UniFi access points";

  # Pinned to the nixpkgs NixOS 26.11 on boksen evaluates with: the same revision on both
  # sides means the store paths built here are the ones that box substitutes from the cache.
  inputs.nixpkgs.url = "github:NixOS/nixpkgs/1fbe61b5b2777efca71359c92e61e1a638760997";

  outputs =
    { nixpkgs, self }:
    let
      lib = nixpkgs.lib;
      version = (builtins.fromTOML (builtins.readFile ./crates/controller/Cargo.toml)).package.version;
      # Only what the build reads, so a change to flake.nix or nix/module.nix does not make a
      # new store path (and a cache miss): the source is fixed as long as the code is.
      src = lib.fileset.toSource {
        root = ./.;
        fileset = lib.fileset.unions [
          ./Cargo.toml
          ./Cargo.lock
          ./crates
          ./web
        ];
      };
    in
    {
      packages = lib.genAttrs [ "x86_64-linux" "aarch64-linux" ] (system: {
        default = nixpkgs.legacyPackages.${system}.callPackage ./nix/apctl.nix {
          inherit src version;
        };
      });

      nixosModules.default = import ./nix/module.nix { inherit self; };
    };
}
