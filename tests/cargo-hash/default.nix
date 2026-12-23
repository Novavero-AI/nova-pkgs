# The workspace of tests/ladder/rust-checks built with cargoHash, and the
# builds that stop.
#
#   checks     the crates fetched at the hash they have
#   unknown    an empty hash, which the fetch stops at, saying the right one
#   staleLock  a source whose lock changed while the version and the hash did
#              not, so the crates in the store are the old lock's
#   git        a lock that names a git repository
let
  pkgs = import ../.. { };
  cargoHash = "sha256-JXOluAaCUI61wL9dGmBUZ3ej2NGl1xkXb9xPHAASc9s=";

  build =
    args:
    pkgs.rustPlatform.buildRustPackage (
      {
        pname = "cargo-hash-checks";
        version = "0.0.0";
        src = ../ladder/rust-checks;
        inherit cargoHash;
      }
      // args
    );

  # The workspace with its lock replaced by a script's.
  withLock =
    name: script:
    derivation {
      inherit name;
      system = "x86_64-windows";
      builder = "${pkgs.busybox-w32}/bin/busybox.exe";
      args = [
        "sh"
        "-c"
        ''
          set -e
          cp -r "$workspace" "$out"
          chmod -R u+w "$out"
          cd "$out"
          ${script}
        ''
      ];
      workspace = ../ladder/rust-checks;
    };
in
{
  checks = build { };
  unknown = build {
    version = "0.0.1";
    cargoHash = "";
  };
  staleLock = build { src = withLock "stale-lock" "echo '# changed' >> Cargo.lock"; };
  git = build {
    version = "0.0.2";
    src = withLock "git-lock" ''cp "${../ladder/cargo-locks/git.lock}" Cargo.lock'';
  };
}
