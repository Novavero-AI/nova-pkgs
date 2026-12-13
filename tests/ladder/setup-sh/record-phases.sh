# A setup hook, which setup.sh sources because the stdenv lists this file
# among defaultNativeBuildInputs, as it sources the hooks of the packages
# its builds take.  It appends the name of each phase to
# $NIX_BUILD_TOP/phases when the phase's last hook runs, so the file holds a
# line for each phase that ran to its end, in order, and none for one that
# was skipped or failed.
recordPhase() {
  echo "$1" >> "$NIX_BUILD_TOP/phases"
}

# The hook a failed build runs from setup.sh's exit handler: which phase it
# stopped in, ahead of the phase's own output in the log.
failureHook() {
  echo "setup.sh: the build failed in ${curPhase:-no phase}, with exit code $exitCode"
}

postUnpackHooks+=("recordPhase unpackPhase")
postPatchHooks+=("recordPhase patchPhase")
postConfigureHooks+=("recordPhase configurePhase")
postBuildHooks+=("recordPhase buildPhase")
postCheckHooks+=("recordPhase checkPhase")
postInstallHooks+=("recordPhase installPhase")
postFixupHooks+=("recordPhase fixupPhase")
