{ pkgs, shell }:
let
  inherit (pkgs) lib;
  arm = pkgs.stdenv.hostPlatform.isAarch64;
  blood = pkgs.llvmPackages.stdenv.mkDerivation {
    pname = "blood";
    version = "0.0.20";
    src = pkgs.fetchurl {
      url = "https://github.com/anomalyco/blood/releases/download/v0.0.20/blood-0.0.20-linux-${
        if arm then "arm64" else "x86_64"
      }.tar.gz";
      sha256 =
        if arm then
          "0a743a752bc9577bb88f3b4a73ca159025f5397d893754c868adaec1799b280c"
        else
          "84c56ebaf9043debfb346ecb1e1463bfe58f95ad533884f2b26b890d7d7d91c7";
    };
    sourceArchive = pkgs.fetchurl {
      url = "https://codeload.github.com/anomalyco/blood/tar.gz/refs/tags/v0.0.20";
      sha256 = "0jdrw924p8i2wghj354g0r20ijxb0f8841649l8l2pwha9r1jj7f";
    };
    dontUnpack = true;
    dontFixup = true;
    dontStrip = true;
    installPhase = ''
      mkdir -p $out/bin
      tar xf $src -C $out/bin blood
      patchelf --set-interpreter ${pkgs.stdenv.cc.bintools.dynamicLinker} $out/bin/blood
      # The precompiled standard library is tied to the original ELF image.
      export HOME=$TMPDIR/home
      export BLOOD_CC=${pkgs.llvmPackages.clang}/bin/clang
      mkdir -p "$HOME" compiler-src
      tar xf $sourceArchive --strip-components=1 -C compiler-src
      cd compiler-src
      $out/bin/blood build --std-store $out/bin/std-store
    '';
    nativeBuildInputs = [
      pkgs.patchelf
      pkgs.llvmPackages.clang
    ];
  };
  deps =
    pkgs.runCommand "leech-blood-deps"
      {
        nativeBuildInputs = [
          blood
          pkgs.git
          pkgs.cacert
        ];
        outputHashMode = "recursive";
        outputHash = "sha256-mg5X6a2OzMFkWhgIETDjn+4LxKBjDgz2RnL4R9rdDGY=";
      }
      ''
        export HOME=$TMPDIR/home XDG_CACHE_HOME=$TMPDIR/cache
        mkdir -p "$HOME"
        cp ${./package.blood} package.blood
        cp ${./package.lock} package.lock
        blood pkg fetch
        mv "$XDG_CACHE_HOME/blood/pkgs" "$out"
        rm -rf "$out/git" "$out/ffi-symbols"
      '';
in
pkgs.llvmPackages.stdenv.mkDerivation {
  pname = "leech";
  version = "unstable";
  src = lib.cleanSourceWith {
    src = ./.;
    filter = p: t: t == "regular" && (lib.hasSuffix ".blood" p || baseNameOf p == "package.lock");
  };
  nativeBuildInputs = [
    blood
    pkgs.llvmPackages.lld
    pkgs.makeWrapper
    pkgs.git
  ];
  BLOOD_CC = shell.BLOOD_CC;
  buildPhase = ''
    export HOME=$TMPDIR/home XDG_CACHE_HOME=$TMPDIR/cache
    mkdir -p "$HOME" "$XDG_CACHE_HOME/blood"
    cp -R ${deps} "$XDG_CACHE_HOME/blood/pkgs"
    chmod -R u+w "$XDG_CACHE_HOME/blood/pkgs"
    blood pkg fetch --offline
    blood build leech.main --release -o leech
  '';
  doCheck = true;
  checkPhase = ''
    blood test
  '';
  installPhase = ''
    install -Dm755 leech $out/bin/leech
    wrapProgram $out/bin/leech --prefix PATH : ${
      lib.makeBinPath [
        pkgs.git
        pkgs.glib
        pkgs.xdg-utils
      ]
    }
  '';
  meta.mainProgram = "leech";
}
