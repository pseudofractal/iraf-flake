{pkgs}: let
  iraf = pkgs.callPackage ./iraf/default.nix {};
in {
  inherit iraf;
  pyraf = pkgs.callPackage ./pyraf/default.nix {inherit iraf;};
}
