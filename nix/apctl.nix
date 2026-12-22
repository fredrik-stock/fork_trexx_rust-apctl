{
  lib,
  buildNpmPackage,
  rustPlatform,
  aws-lc,
  pkg-config,
  sqlite,
  src,
  version,
}:

let
  web = buildNpmPackage {
    pname = "apctl-web";
    inherit version src;
    sourceRoot = "source/web";
    npmDepsHash = "sha256-VoK+j9FiVIQ9eMWNsGMn/aqgfGCzUHLPa9BwtEEUc/4=";
    installPhase = "cp -r dist $out";
  };
in
rustPlatform.buildRustPackage {
  pname = "apctl";
  inherit version src;

  cargoHash = "sha256-j5POHpNPbCmAlnWnVMqCG8J9SuLFfmDIfCeKX+/AhRU=";

  # rust-embed reads ../../web/dist from crates/controller/src at compile time.
  preBuild = "cp -r ${web} web/dist";

  # cargo-setup-hook exports AWS_LC_SYS_USE_SYSTEM=1 and LIBSQLITE3_SYS_USE_PKG_CONFIG=1
  # for every Rust build, so both crates need the system libraries present.
  nativeBuildInputs = [ pkg-config ];
  buildInputs = [
    aws-lc
    sqlite
  ];

  cargoBuildFlags = [ "--workspace" ];
  # The tests that matter read capture fixtures the project does not publish and return
  # early as passed without them.
  doCheck = false;

  # --target puts the binaries in target/<triple>/release rather than target/release.
  installPhase = ''
    runHook preInstall
    for bin in apctl informdump; do
      install -Dm755 "$(find target -maxdepth 3 -type f -name "$bin" -path '*/release/*' -print -quit)" "$out/bin/$bin"
    done
    runHook postInstall
  '';

  meta = {
    description = "Self-hosted controller for UniFi access points";
    homepage = "https://github.com/trexx/rust-apctl";
    license = lib.licenses.mit;
    mainProgram = "apctl";
  };
}
