{
  description = "Nix expressions for Image Reduction and Analysis Facility (IRAF) and PyRAF";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/bfc1b8a4574108ceef22f02bafcf6611380c100d";
  };

  outputs = {
    self,
    nixpkgs,
  }: let
    systems = [
      "x86_64-linux"
      "aarch64-linux"
      "x86_64-darwin"
      "aarch64-darwin"
    ];
    forAllSystems = nixpkgs.lib.genAttrs systems;
  in {
    packages = forAllSystems (
      system: let
        pkgs = import nixpkgs {inherit system;};
        astroPackages = import ./pkgs {inherit pkgs;};
      in
        astroPackages
        // {
          default = astroPackages.pyraf;
        }
    );

    apps = forAllSystems (system: let
      pkgs = import nixpkgs {inherit system;};
      astroPackages = import ./pkgs {inherit pkgs;};
    in {
      default = {
        type = "app";
        program = "${astroPackages.pyraf}/bin/pyraf";
      };
      pyraf = {
        type = "app";
        program = "${astroPackages.pyraf}/bin/pyraf";
      };
      iraf = {
        type = "app";
        program = "${astroPackages.iraf}/bin/cl";
      };
    });

    devShells = forAllSystems (system: let
      pkgs = import nixpkgs {inherit system;};
      astroPackages = import ./pkgs {inherit pkgs;};
    in {
      default = pkgs.mkShell {
        buildInputs = [
          pkgs.nixpkgs-fmt
        ];
      };

      iraf = pkgs.mkShell {
        buildInputs = [
          astroPackages.iraf
        ];
        shellHook = ''
          echo "IRAF development environment"
          echo "Run 'cl' to start the IRAF command language"
        '';
      };

      pyraf = pkgs.mkShell {
        buildInputs = [
          astroPackages.pyraf
        ];
        shellHook = ''
          echo "PyRAF development environment"
          echo "Run 'pyraf' to start the Python IRAF interface"
          echo ""
          echo "Graphics backends:"
          echo "  - Default: Tkinter (X11/XWayland)"
          echo "  - Native Wayland: PYRAFGRAPHICS=matplotlib MPLBACKEND=QtAgg pyraf"
          echo "  - Headless: PYRAFGRAPHICS=matplotlib MPLBACKEND=Agg pyraf"
        '';
      };
    });
  };
}
