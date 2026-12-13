# The package's own builder, which source-stdenv.sh sources once setup has
# run.  genericBuild runs the phases; the record that record-phases.sh kept
# of those that ran is then copied into the output, where CI reads it.
genericBuild

mkdir -p "$out/nix-support"
cp "$NIX_BUILD_TOP/phases" "$out/nix-support/phases"
