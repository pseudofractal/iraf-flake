{
  lib,
  python3,
  fetchFromGitHub,
  xorg,
  makeWrapper,
  iraf,
  tcsh,
  coreutils,
  less,
  which,
}:
let
  # Inherit IRAF architecture info for environment setup
  inherit (iraf) irafArch;
in
python3.pkgs.buildPythonApplication rec {
  pname = "pyraf";
  version = "unstable-2026-01-31";
  pyproject = true;

  src = fetchFromGitHub {
    owner = "iraf-community";
    repo = "pyraf";
    rev = "bbc20611ce37a725a842ef9cb94938d6025a3d25";
    hash = "sha256-xKByar8w9hsa52U1zuJipd/V3iNzeB0RArlvSI3Yf5s=";
  };

  build-system = [
    python3.pkgs.setuptools
    python3.pkgs.setuptools-scm
  ];

  # libX11 needed for xutil.c extension module
  buildInputs = [ xorg.libX11 ];

  dependencies = with python3.pkgs; [
    numpy
    configobj
    tkinter
    matplotlib # For Wayland/headless graphics backend
  ];

  nativeBuildInputs = [ makeWrapper ];

  # Tests require IRAF runtime which isn't available during build
  doCheck = false;

  # Set version for setuptools-scm since we're building from a commit
  env.SETUPTOOLS_SCM_PRETEND_VERSION = "2.2.3.post1";

  # Runtime dependencies (need tcsh, coreutils etc. from IRAF)
  runtimeDeps = [
    coreutils
    tcsh
    less
    which
    iraf
  ];

  postInstall = ''
    # Move the original pyraf script aside
    mv $out/bin/pyraf $out/bin/.pyraf-wrapped

    # Create auto-initializing wrapper for pyraf
    # Similar to the IRAF cl wrapper - sets up ~/.iraf automatically
    cat > "$out/bin/pyraf" << 'PYRAFWRAPPER_EOF'
#!/bin/sh
# PyRAF wrapper with automatic IRAF initialization
# This wrapper ensures ~/.iraf exists and is properly configured

IRAF_HOME="$HOME/.iraf"
IRAF_ROOT="@iraf_root@"

# Create ~/.iraf directory structure if it doesn't exist
if [ ! -d "$IRAF_HOME" ]; then
    mkdir -p "$IRAF_HOME"
fi

# Create subdirectories if missing
for dir in cache imdir uparm; do
    if [ ! -d "$IRAF_HOME/$dir" ]; then
        mkdir -p "$IRAF_HOME/$dir"
    fi
done

# Copy login.cl if it doesn't exist (first run)
if [ ! -f "$IRAF_HOME/login.cl" ]; then
    cp "$IRAF_ROOT/unix/hlib/login.cl" "$IRAF_HOME/login.cl"
    chmod u+w "$IRAF_HOME/login.cl"
    echo "Initialized IRAF home directory: $IRAF_HOME"
fi

# Change to IRAF home directory (PyRAF/CL expects to run from there)
cd "$IRAF_HOME"

# Set IRAF environment variables
export iraf="$IRAF_ROOT"
export IRAFARCH="@irafArch@"
export TERM="''${TERM:-xterm}"
export PATH="@runtimePath@:$PATH"

# Set default graphics backend hints
# tkplot works on X11/XWayland; for native Wayland use PYRAFGRAPHICS=matplotlib
export PYRAFGRAPHICS="''${PYRAFGRAPHICS:-tkplot}"

# Execute the real pyraf
exec "@out@/bin/.pyraf-wrapped" "$@"
PYRAFWRAPPER_EOF

    # Substitute placeholders in the wrapper
    sed -i \
      -e "s|@iraf_root@|${iraf}/lib/iraf/|g" \
      -e "s|@irafArch@|${irafArch}|g" \
      -e "s|@runtimePath@|${lib.makeBinPath runtimeDeps}|g" \
      -e "s|@out@|$out|g" \
      "$out/bin/pyraf"
    chmod +x "$out/bin/pyraf"
  '';

  # Expose iraf package for reference
  passthru = {
    inherit iraf;
  };

  meta = with lib; {
    description = "Python interface to IRAF (Image Reduction and Analysis Facility)";
    longDescription = ''
      PyRAF is a command language for running IRAF tasks that is based on
      the Python scripting language. It provides a more modern and powerful
      alternative to the original IRAF CL (command language).
      
      Graphics:
      - Default: Tkinter (X11-based, works via XWayland on Wayland)
      - For native Wayland: PYRAFGRAPHICS=matplotlib MPLBACKEND=QtAgg pyraf
      - For headless: PYRAFGRAPHICS=matplotlib MPLBACKEND=Agg pyraf
    '';
    homepage = "https://github.com/iraf-community/pyraf";
    license = licenses.bsd3;
    platforms = iraf.meta.platforms;
    maintainers = [ ];
    mainProgram = "pyraf";
  };
}
