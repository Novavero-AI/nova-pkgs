# The small amount of lib this package set needs.
#
# nixpkgs gets these from `lib`; nova-nix has no nixpkgs to draw on while
# bootstrapping itself, so the functions that make a package set a package
# set are defined here, in terms of builtins only.  Each is nixpkgs' by name
# and meaning, so a package written against either reads the same.
rec {
  # fix f
  #
  # The value x with x = f x: a set that refers to itself through the
  # argument its definition takes.
  fix =
    f:
    let
      x = f x;
    in
    x;

  # extends overlay base
  #
  # base, a function of the final set, with overlay's attributes added to
  # what it makes.  overlay takes the final set and the set before it:
  # final: prev: { ... }.
  extends =
    overlay: base: final:
    let
      prev = base final;
    in
    prev // overlay final prev;

  # makeOverridable f args
  #
  # f args, which gains an `override` that calls f again with some arguments
  # changed (a set to merge in, or a function of the arguments so far).  When
  # the result has `overrideAttrs`, as a stdenv.mkDerivation package does,
  # that is kept overridable too, so an override and an overrideAttrs
  # compose in either order.  A result that is no set is returned as it is.
  makeOverridable =
    f: args:
    let
      result = f args;

      override =
        newArgs: makeOverridable f (args // (if builtins.isFunction newArgs then newArgs args else newArgs));

      overrideAttrs = fdrv: makeOverridable (inner: (f inner).overrideAttrs fdrv) args;
    in
    if builtins.isAttrs result then
      result // { inherit override; } // (if result ? overrideAttrs then { inherit overrideAttrs; } else { })
    else
      result;

  # callPackageWith autoArgs fn args
  #
  # Import `fn` and call it with the arguments it names, taken from `autoArgs`,
  # with `args` overriding.  This is what lets a package.nix declare its
  # dependencies as formal parameters -- { stdenv, zlib }: ... -- instead of
  # reaching across the tree with a relative import.  Modelled on nixpkgs'
  # lib.customisation.callPackageWith, minus the spelling suggestions.  The
  # result is overridable (makeOverridable).
  callPackageWith =
    autoArgs: fn: args:
    let
      f = if builtins.isFunction fn then fn else import fn;
      fargs = builtins.functionArgs f;

      # Everything the function will receive: the automatic arguments it named,
      # plus the explicit ones.
      allArgs = builtins.intersectAttrs fargs autoArgs // args;

      # Formals we could not supply.  The attribute's value is true when the
      # formal has a default, so an unsupplied one is only an error if false.
      unpassed = builtins.removeAttrs fargs (builtins.attrNames allArgs);
      required = builtins.filter (name: !unpassed.${name}) (builtins.attrNames unpassed);
    in
    if required == [ ] then
      makeOverridable f allArgs
    else
      throw "callPackage: ${toString fn} called without required argument(s): ${builtins.concatStringsSep ", " required}";
}
