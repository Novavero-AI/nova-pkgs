# Installs the script that the bash stdenv sources for a package that takes this
# one as a build input.  nuStdenv reads none: a package gives it providesPhases.
export def install [hook: string] {
  let support = $env.out | path join nix-support
  mkdir $support
  cp $hook ($support | path join setup-hook)
}
