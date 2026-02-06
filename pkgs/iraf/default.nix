{
  stdenv,
  lib,
  fetchFromGitHub,
  gfortran,
  bison,
  flex,
  pkg-config,
  ncurses,
  libxcrypt-legacy,
  curl,
  expat,
  zlib,
  readline,
  perl,
  coreutils,
  makeWrapper,
  tcsh,
  bash,
  less,
  which,
}: let
  irafArch =
    if stdenv.isLinux && stdenv.hostPlatform.is64bit
    then "linux64"
    else if stdenv.isLinux
    then "linux"
    else if stdenv.isDarwin && stdenv.hostPlatform.isx86_64
    then "macintel"
    else if stdenv.isDarwin && stdenv.hostPlatform.isAarch64
    then "macos64"
    else if stdenv.isDarwin
    then "macosx"
    else "linux64";

  irafBits =
    if stdenv.hostPlatform.is64bit
    then "64"
    else "32";
  irafEndian =
    if stdenv.hostPlatform.isLittleEndian
    then "little"
    else "big";

  irafHeader =
    if stdenv.hostPlatform.is64bit
    then "iraf64.h"
    else "iraf32.h";
  machHeader =
    if stdenv.hostPlatform.is64bit
    then "mach64.h"
    else "mach32.h";
  swapHeader =
    if stdenv.hostPlatform.isLittleEndian
    then "swaple.h"
    else "swapbe.h";
in
  stdenv.mkDerivation rec {
    pname = "iraf";
    version = "unstable-2024-02-06";

    src = fetchFromGitHub {
      owner = "pseudofractal";
      repo = "iraf";
      rev = "9832cb024";
      hash = "sha256-RYXmwufsH3zK+nG8u5B2+sf6p+wHHTODyrqnChhtqps=";
    };

    env.NIX_CFLAGS_COMPILE = toString [
      "-O0"
      "-fcommon"
      "-fno-PIE"
      "-std=gnu89"
      "-Wno-error"
      "-Wno-implicit-function-declaration"
      "-Wno-int-conversion"
      "-Wno-incompatible-pointer-types"
      "-Wno-builtin-declaration-mismatch"
    ];

    env.NIX_LDFLAGS = toString ["-no-pie"];
    hardeningDisable = ["all"];
    enableParallelBuilding = false;

    nativeBuildInputs = [gfortran bison flex pkg-config perl coreutils makeWrapper which];
    buildInputs = [ncurses libxcrypt-legacy curl expat zlib readline tcsh bash];
    runtimeDeps = [coreutils tcsh bash less which];

    inherit irafArch irafBits irafEndian irafHeader machHeader swapHeader;

    postPatch = ''
      patchShebangs .

      cat > unix/hlib/irafarch.sh << IRAFARCH_EOF
      #!/bin/sh
      IRAF_ARCH="${irafArch}"
      IRAF_BITS="${irafBits}"
      IRAF_ENDIAN="${irafEndian}"
      case "\$1" in
        -nbits) echo "\$IRAF_BITS" ;;
        -endian) echo "\$IRAF_ENDIAN" ;;
        -current|-mach|-hsi|-actual|-set|"") echo "\$IRAF_ARCH" ;;
        *) echo "\$IRAF_ARCH" ;;
      esac
      IRAFARCH_EOF
      chmod +x unix/hlib/irafarch.sh

      # Fix shell paths
      find . -type f \( -name "*.sh" -o -name "*.csh" -o -name "*.c" -o -name "*.h" \) -print0 | \
        xargs -0 -r sed -i \
          -e 's|#!/bin/csh|#!${tcsh}/bin/tcsh|g' \
          -e 's|#!/bin/sh|#!${bash}/bin/sh|g' \
          -e 's|/bin/csh|${tcsh}/bin/tcsh|g'

      substituteInPlace Makefile \
        --replace 'export iraf = $(shell pwd)/' 'export iraf ?= $(shell pwd)/'

      # Fix external package paths
      substituteInPlace unix/hlib/extpkg.cl \
        --replace '!!/bin/pwd' '!!pwd' \
        --replace '/bin/rm' 'rm'

      # Pre-link headers
      ln -sf ${irafHeader} unix/hlib/iraf.h
      ln -sf ${machHeader} unix/hlib/mach.h
      ln -sf ${swapHeader} unix/hlib/swap.h

    '';

    preConfigure = ''
      export HOME="$TMPDIR"
      mkdir -p $HOME/.iraf/uparm

      cat > $HOME/login.cl << 'LOGINCL_EOF'
      # -- Standard Setup --
      stty xterm
      set home = (envget("HOME") // "/.iraf/")
      set uparm = "home$uparm/"
      set userid = "iraf"

      # -- Load Environment Definitions (Critical) --
      cl < "hlib$zzsetenv.def"

      keep
      LOGINCL_EOF
    '';

    configurePhase = ''
      runHook preConfigure
      mkdir -p bin.${irafArch} noao/bin.${irafArch} unix/bin.${irafArch}
      rm -rf bin unix/bin noao/bin
      ln -s bin.${irafArch} bin
      ln -s bin.${irafArch} noao/bin
      ln -s bin.${irafArch} unix/bin
      runHook postConfigure
    '';

    buildPhase = ''
      runHook preBuild

      export HOME="$TMPDIR"

      echo "Building IRAF for ${irafArch}"

      export iraf="$(pwd)/"
      export IRAFARCH="${irafArch}"
      export arch=".${irafArch}"
      export hostid="unix"
      export host="$iraf$hostid/"
      export hlib="$host/hlib/"
      export hbin="$host/bin$arch/"
      export tmp="$TMPDIR/"

      make sysgen \
        iraf="$iraf" \
        IRAFARCH="${irafArch}" \
        CC="${stdenv.cc}/bin/cc" \
        tmp="$TMPDIR/"

      echo "Cleaning up broken symlinks..."
      find . -type l ! -exec test -e {} \; -delete

      runHook postBuild
    '';

    doCheck = false;

    installPhase = ''
      runHook preInstall

      mkdir -p $out/lib/iraf $out/bin $out/share/man/man1 $out/etc/iraf

      cp -a bin* dev extern include lib local math mkpkg noao pkg sys test unix \
        $out/lib/iraf/

      iraf_root="$out/lib/iraf/"
      hlib_path="$out/lib/iraf/unix/hlib/"
      hbin_path="$out/lib/iraf/unix/bin.${irafArch}/"

      # Patch scripts with final paths
      for script in irafcl.sh setup.sh mkiraf.sh; do
        if [ -f "$hlib_path/$script" ]; then
          sed -i "s|^[[:space:]]*d_iraf=.*|d_iraf=\"$iraf_root\"|" "$hlib_path/$script"
        fi
      done

      if [ -f "$hlib_path/setup.csh" ]; then
        sed -i "s|^[[:space:]]*set[[:space:]]*d_iraf[[:space:]]*=.*|set d_iraf = \"$iraf_root\"|" "$hlib_path/setup.csh"
      fi

      # Install deterministic irafarch.sh
      cat > "$hlib_path/irafarch.sh" << IRAFARCH_FINAL_EOF
      #!/bin/sh
      IRAF_ARCH="${irafArch}"
      IRAF_BITS="${irafBits}"
      IRAF_ENDIAN="${irafEndian}"
      case "\$1" in
        -nbits) echo "\$IRAF_BITS" ;;
        -endian) echo "\$IRAF_ENDIAN" ;;
        -current|-mach|-hsi|-actual|-set|"") echo "\$IRAF_ARCH" ;;
        *) echo "\$IRAF_ARCH" ;;
      esac
      IRAFARCH_FINAL_EOF
      chmod +x "$hlib_path/irafarch.sh"

      echo "$iraf_root" > $out/etc/iraf/irafroot

      # --- WRAPPERS ---

      # 1. CL Wrapper
      if [ -f "$hlib_path/irafcl.sh" ]; then
        makeWrapper "$hlib_path/irafcl.sh" "$out/bin/cl" \
          --set iraf "$iraf_root" \
          --set IRAFARCH "${irafArch}" \
          --set TERM "''${TERM:-xterm}" \
          --prefix PATH : "${lib.makeBinPath runtimeDeps}"
        ln -sf cl "$out/bin/ecl"
      fi

      # 2. MKIRAF Wrapper (User Setup)
      # This runs in the USER'S home, so it sees their real config.
      if [ -f "$hlib_path/mkiraf.sh" ]; then
        makeWrapper "$hlib_path/mkiraf.sh" "$out/bin/mkiraf" \
          --set iraf "$iraf_root" \
          --set IRAFARCH "${irafArch}" \
          --run 'export HOME=$HOME' \
          --prefix PATH : "${lib.makeBinPath runtimeDeps}"
      fi

      # 3. Host Tools
      for tool in mkpkg rmbin rmfiles rtar sgidispatch wtar xc xyacc generic; do
        if [ -f "$hbin_path/$tool.e" ]; then
          makeWrapper "$hbin_path/$tool.e" "$out/bin/$tool" \
            --set iraf "$iraf_root" \
            --set IRAFARCH "${irafArch}" \
            --prefix PATH : "${lib.makeBinPath runtimeDeps}"
        fi
      done

      # Man pages
      for manpage in \
        "$hlib_path/mkiraf.man:mkiraf.1" \
        "$hlib_path/irafcl.man:irafcl.1" \
        "$out/lib/iraf/unix/boot/mkpkg/mkpkg.man:mkpkg.1" \
        "$out/lib/iraf/unix/boot/spp/xc.man:xc.1" \
        "$out/lib/iraf/unix/boot/xyacc/xyacc.man:xyacc.1" \
        "$out/lib/iraf/unix/boot/generic/generic.man:generic.1" \
        "$out/lib/iraf/unix/gdev/sgidev/sgidispatch.man:sgidispatch.1"
      do
        src="''${manpage%%:*}"
        dst="''${manpage##*:}"
        if [ -f "$src" ]; then
          cp "$src" "$out/share/man/man1/$dst"
        fi
      done
      ln -sf irafcl.1 "$out/share/man/man1/cl.1"

      runHook postInstall
    '';

    postFixup = ''
      patchShebangs $out/lib/iraf/unix/hlib/*.sh
      patchShebangs $out/lib/iraf/unix/hlib/*.csh 2>/dev/null || true
    '';

    meta = with lib; {
      description = "Image Reduction and Analysis Facility (Community Edition)";
      homepage = "https://iraf-community.github.io/";
      license = licenses.mit;
      platforms = ["x86_64-linux" "aarch64-linux" "x86_64-darwin" "aarch64-darwin"];
      mainProgram = "cl";
    };
  }
