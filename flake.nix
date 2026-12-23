{
  description = "Pure file overlays and Markdown appendices for plugin directories";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/a349d4b3ce421fa2a68b233bf13609665ebf0884";

  outputs =
    { self, nixpkgs }:
    let
      lib = import ./lib;
      eachSystem = nixpkgs.lib.genAttrs [
        "aarch64-darwin"
        "aarch64-linux"
        "x86_64-linux"
      ];
    in
    {
      inherit lib;
      packages = eachSystem (
        system:
        import ./examples {
          inherit lib;
          pkgs = nixpkgs.legacyPackages.${system};
        }
      );
      devShells = eachSystem (
        system:
        let
          pkgs = nixpkgs.legacyPackages.${system};
        in
        builtins.mapAttrs (
          _: plugin:
          pkgs.mkShellNoCC {
            FIELD_GUIDE_PLUGIN = "${plugin}";
          }
        ) self.packages.${system}
      );
      checks = eachSystem (
        system:
        import ./tests {
          inherit lib;
          pkgs = nixpkgs.legacyPackages.${system};
          examples = self.packages.${system};
        }
      );
    };
}
