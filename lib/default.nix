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

  # escapeShellArg arg
  #
  # arg, which toString makes a string, as one word of a POSIX shell command
  # that the shell reads as it is: in single quotes, where each single quote
  # the string holds is closed, written escaped and reopened.
  escapeShellArg = arg: "'${builtins.replaceStrings [ "'" ] [ "'\\''" ] (toString arg)}'";

  # makeMkDerivation derive fnOrAttrs
  #
  # A stdenv's mkDerivation, for the stdenv whose derive takes a package's
  # attributes to its derivation.  fnOrAttrs is the package's attributes, or
  # a function of them as they end up (finalAttrs: { ... }), so an attribute
  # can read the others and what an override changed.
  #
  # The package is derive's derivation, with:
  #   name           pname-version, when the attributes give no name
  #   enableParallelInstalling
  #                  set where the attributes set enableParallelBuilding,
  #                  unless they say otherwise, as nixpkgs' mkDerivation
  #                  sets it
  #   srcs           what the package fetches, which ci/sources.nix
  #                  collects: its src, unless that is a path in the tree.
  #                  An srcs among the attributes reaches the builder alone,
  #                  so a package that fetches more sets srcs on the result
  #   meta           kept out of the attributes derive sees, since a
  #                  derivation would put a set in the builder's
  #                  environment, and kept on the package
  #   passthru       likewise, and its attributes are the package's own
  #   overrideAttrs  the package again with attributes changed: by a
  #                  function of the old attributes, or of the final ones
  #                  and the old ones
  makeMkDerivation =
    derive: fnOrAttrs:
    let
      extensible =
        rattrs:
        let
          attrs = rattrs (attrs // { inherit finalPackage overrideAttrs; });
          name = attrs.name or "${attrs.pname}-${attrs.version}";
          parallelInstalling =
            if attrs.enableParallelBuilding or false then
              { enableParallelInstalling = attrs.enableParallelInstalling or true; }
            else
              { };
          derivationAttrs =
            (builtins.removeAttrs attrs [ "meta" "passthru" ]) // parallelInstalling // { inherit name; };
          passthru = attrs.passthru or { };

          finalPackage =
            derive derivationAttrs
            // {
              srcs = if (attrs.src or null) ? outputHash then [ attrs.src ] else [ ];
            }
            // passthru
            // {
              inherit overrideAttrs passthru;
              meta = attrs.meta or { };
            };

          overrideAttrs =
            f:
            extensible (
              extends (
                final: prev:
                let
                  changed = f prev;
                in
                if builtins.isFunction changed then f final prev else changed
              ) rattrs
            );
        in
        finalPackage;
    in
    extensible (if builtins.isFunction fnOrAttrs then fnOrAttrs else _finalAttrs: fnOrAttrs);}
