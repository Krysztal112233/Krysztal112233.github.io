{
  description = "Development environment and static build for Krysztal's blog";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
  };

  outputs =
    { nixpkgs, ... }:
    let
      systems = [
        "x86_64-linux"
        "aarch64-linux"
      ];
      forEachSystem = nixpkgs.lib.genAttrs systems;
      pkgsFor = system: import nixpkgs { inherit system; };
      nodejsFor = pkgs: pkgs.nodejs_24;
      pnpmFor =
        pkgs:
        pkgs.pnpm_10.override {
          nodejs-slim = nodejsFor pkgs;
        };
    in
    {
      packages = forEachSystem (
        system:
        let
          pkgs = pkgsFor system;
          nodejs = nodejsFor pkgs;
          pnpm = pnpmFor pkgs;
        in
        {
          default = pkgs.stdenv.mkDerivation (finalAttrs: {
            pname = "krysztal-astro";
            version = "1.0.0";
            src = ./.;

            nativeBuildInputs = [
              nodejs
              pnpm
              pkgs.pnpmConfigHook
            ];

            pnpmDeps = pkgs.fetchPnpmDeps {
              inherit (finalAttrs) pname version src;
              inherit pnpm;
              fetcherVersion = 5;
              hash = "sha256-/1zTAK+QrM7sBQCRrrMwWyRJXn3iHXYB9rN4PBIoMbM=";
            };

            buildPhase = ''
              runHook preBuild
              pnpm build
              runHook postBuild
            '';

            installPhase = ''
              runHook preInstall
              mkdir -p "$out"
              cp -r dist/. "$out"/
              runHook postInstall
            '';
          });
        }
      );

      devShells = forEachSystem (
        system:
        let
          pkgs = pkgsFor system;
        in
        {
          default = pkgs.mkShell {
            packages = [
              (nodejsFor pkgs)
              (pnpmFor pkgs)
              pkgs.rumdl
            ];
          };
        }
      );
    };
}
