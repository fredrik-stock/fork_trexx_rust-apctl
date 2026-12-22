{
  description = "apctl, a controller for UniFi access points";

  # Pinned to the nixpkgs NixOS 26.05 on boksen evaluates with: the same revision on both
  # sides means the store paths built here are the ones that box substitutes from the cache.
  inputs.nixpkgs.url = "github:NixOS/nixpkgs/1f607aa79b6356ed45d3cd3c8079c196e79efa2c";

  outputs =
    { nixpkgs, self }:
    {
      packages = nixpkgs.lib.genAttrs [ "x86_64-linux" "aarch64-linux" ] (system: {
        default = nixpkgs.legacyPackages.${system}.callPackage ./nix/apctl.nix {
          src = self;
          version = (builtins.fromTOML (builtins.readFile ./crates/controller/Cargo.toml)).package.version;
        };
      });

      nixosModules.default = import ./nix/module.nix;
    };
}
