# NixOS modules: evalModules, which makes one configuration of many modules, and
# the marks a definition can have, such as mkIf and mkDefault.
#
# Adapted from lib/modules.nix of nixpkgs at commit
# 5e2f6c8787701ec105f86fce837f4e1d85cd36fc, under the MIT License (see NOTICE).
# Each function is nixpkgs' own, letter by letter but for those outside ASCII, so
# that a module reads the same here and there and a later version can be compared.
#
# Left out are the comments that nixpkgs' manual is made from, and
# aliases and renamed options, and the import of JSON and TOML files.
{ lib }:
let
  inherit (builtins)
    addErrorContext
    attrNames
    concatLists
    elem
    elemAt
    filter
    genList
    genericClosure
    head
    isAttrs
    isList
    isString
    length
    seq
    substring
    typeOf
    unsafeGetAttrPos
    ;
  inherit (lib)
    all
    any
    attrByPath
    attrValues
    catAttrs
    concatMap
    concatStringsSep
    escapeNixString
    foldl'
    functionArgs
    init
    isConvertibleWithToString
    isFunction
    last
    levenshtein
    levenshteinAtMost
    mapAttrs
    min
    mkOption
    optional
    optionalString
    pipe
    recursiveUpdate
    remove
    reverseList
    setAttrByPath
    showDefs
    showFiles
    showOption
    sort
    sortOn
    take
    trim
    types
    unknownModule
    warn
    warnIf
    zipAttrs
    zipAttrsWith
    ;
in
rec {
  catDisabled = catAttrs "disabled";

  catModules = catAttrs "module";

  catValues = catAttrs "value";

  catFiles = catAttrs "file";

  showDeclPrefix =
    loc: decl: prefix:
    " - option(s) with prefix `${showOption (loc ++ [ prefix ])}' in module `${decl._file}'";

  showRawDecls =
    loc: decls:
    concatStringsSep "\n" (
      sort (a: b: a < b) (concatMap (decl: map (showDeclPrefix loc decl) (attrNames decl.options)) decls)
    );

  evalModules =
    evalModulesArgs@{
      modules,
      prefix ? [ ],
      # This should only be used for special arguments that need to be evaluated
      # when resolving module structure (like in imports). For everything else,
      # there's _module.args. If specialArgs.modulesPath is defined it will be
      # used as the base path for disabledModules.
      specialArgs ? { },
      # `class`:
      # A nominal type for modules. When set and non-null, this adds a check to
      # make sure that only compatible modules are imported.
      class ? null,
      # This would be remove in the future, Prefer _module.args option instead.
      args ? { },
      # This would be remove in the future, Prefer _module.check option instead.
      check ? true,
    }:
    let
      withWarnings =
        x:
        warnIf (evalModulesArgs ? args)
          "The args argument to evalModules is deprecated. Please set config._module.args instead."
          warnIf
          (evalModulesArgs ? check)
          "The check argument to evalModules is deprecated. Please set config._module.check instead."
          x;

      legacyModules =
        optional (evalModulesArgs ? args) {
          config = {
            _module.args = args;
          };
        }
        ++ optional (evalModulesArgs ? check) {
          config = {
            _module.check = mkDefault check;
          };
        };
      regularModules = modules ++ legacyModules;

      # This internal module declare internal options under the `_module'
      # attribute.  These options are fragile, as they are used by the
      # module system to change the interpretation of modules.
      #
      # When extended with extendModules or moduleType, a fresh instance of
      # this module is used, to avoid conflicts and allow chaining of
      # extendModules.
      internalModule = rec {
        _file = "lib/modules.nix";

        key = _file;

        options = {
          _module.args = mkOption {
            # Because things like `mkIf` are entirely useless for
            # `_module.args` (because there's no way modules can check which
            # arguments were passed), we'll use `lazyAttrsOf` which drops
            # support for that, in turn it's lazy in its values. This means e.g.
            # a `_module.args.pkgs = import (fetchTarball { ... }) {}` won't
            # start a download when `pkgs` wasn't evaluated.
            type = types.lazyAttrsOf types.raw;
            # Only render documentation once at the root of the option tree,
            # not for all individual submodules.
            # Allow merging option decls to make this internal regardless.
            ${
              if prefix == [ ] then
                null # unset => visible
              else
                "internal"
            } =
              true;
            # TODO: Change the type of this option to a submodule with a
            # freeformType, so that individual arguments can be documented
            # separately
            description = ''
              Additional arguments passed to each module in addition to ones
              like `lib`, `config`,
              and `pkgs`, `modulesPath`.

              This option is also available to all submodules. Submodules do not
              inherit args from their parent module, nor do they provide args to
              their parent module or sibling submodules. The sole exception to
              this is the argument `name` which is provided by
              parent modules to a submodule and contains the attribute name
              the submodule is bound to, or a unique generated name if it is
              not bound to an attribute.

              Some arguments are already passed by default, of which the
              following *cannot* be changed with this option:
              - {var}`lib`: The nixpkgs library.
              - {var}`config`: The results of all options after merging the values from all modules together.
              - {var}`options`: The options declared in all modules.
              - {var}`specialArgs`: The `specialArgs` argument passed to `evalModules`.
              - All attributes of {var}`specialArgs`

                Whereas option values can generally depend on other option values
                thanks to laziness, this does not apply to `imports`, which
                must be computed statically before anything else.

                For this reason, callers of the module system can provide `specialArgs`
                which are available during import resolution.

                For NixOS, `specialArgs` includes
                {var}`modulesPath`, which allows you to import
                extra modules from the nixpkgs package tree without having to
                somehow make the module aware of the location of the
                `nixpkgs` or NixOS directories.
                ```
                { modulesPath, ... }: {
                  imports = [
                    (modulesPath + "/profiles/minimal.nix")
                  ];
                }
                ```

              For NixOS, the default value for this option includes at least this argument:
              - {var}`pkgs`: The nixpkgs package set according to
                the {option}`nixpkgs.pkgs` option.
            '';
          };

          _module.check = mkOption {
            type = types.bool;
            internal = true;
            default = true;
            description = "Whether to check whether all option definitions have matching declarations.";
          };

          _module.freeformType = mkOption {
            type = types.nullOr types.optionType;
            internal = true;
            default = null;
            description = ''
              If set, merge all definitions that don't have an associated option
              together using this type. The result then gets combined with the
              values of all declared options to produce the final `
              config` value.

              If this is `null`, definitions without an option
              will throw an error unless {option}`_module.check` is
              turned off.
            '';
          };

          _module.specialArgs = mkOption {
            readOnly = true;
            internal = true;
            description = ''
              Externally provided module arguments that can't be modified from
              within a configuration, but can be used in module imports.
            '';
          };
        };

        config = {
          _module.args = {
            inherit extendModules;
            moduleType = type;
          };
          _module.specialArgs = specialArgs;
        };
      };

      # This function takes an empty attrset as an argument.
      # It could theoretically be replaced with its body,
      # but such a binding is avoided to allow for earlier garbage collection.
      doCollect =
        { }:
        collectModules class (specialArgs.modulesPath or "") (regularModules ++ [ internalModule ]) (
          {
            inherit
              lib
              options
              specialArgs
              ;
            _class = class;
            _prefix = prefix;
            config = addErrorContext "if you get an infinite recursion here, you probably reference `config` in `imports`. If you are trying to achieve a conditional import behavior dependent on `config`, consider importing unconditionally, and using `mkEnableOption` and `mkIf` to control its effect." config;
          }
          // specialArgs
        );

      merged = mergeModules prefix (reverseList (doCollect { }).modules);

      options = merged.matchedOptions;

      config =
        let
          # For definitions that have an associated option
          declaredConfig =
            let
              recurse = mapAttrs (n: v: if v._type or null == "option" then v.value else recurse v);
            in
            recurse options;

          # If freeformType is set, this is for definitions that don't have an associated option
          freeformConfig =
            let
              defs = map (def: {
                file = def.file;
                value = setAttrByPath def.prefix def.value;
              }) merged.unmatchedDefns;
            in
            if defs == [ ] then { } else declaredConfig._module.freeformType.merge prefix defs;

        in
        if declaredConfig._module.freeformType == null then
          declaredConfig
        # Because all definitions that had an associated option ended in
        # declaredConfig, freeformConfig can only contain the non-option
        # paths, meaning recursiveUpdate will never override any value
        else
          recursiveUpdate freeformConfig declaredConfig;

      checkUnmatched =
        if config._module.check && config._module.freeformType == null && merged.unmatchedDefns != [ ] then
          let
            firstDef = head merged.unmatchedDefns;
            baseMsg =
              let
                optText = showOption (prefix ++ firstDef.prefix);
                defText =
                  addErrorContext
                    "while evaluating the error message for definitions for `${optText}', which is an option that does not exist"
                    (addErrorContext "while evaluating a definition from `${firstDef.file}'" (showDefs [ firstDef ]));

                # absInvalidOptionParent is absolute; other variables are relative to the submodule prefix
                absInvalidOptionParent = init (prefix ++ firstDef.prefix);
                invalidOptionParent = init firstDef.prefix;
                siblingOptionNames = attrNames (attrByPath invalidOptionParent { } options);
                candidateNames =
                  if invalidOptionParent == [ ] then remove "_module" siblingOptionNames else siblingOptionNames;
                invalidOptionName = last firstDef.prefix;
                # For small option sets, check all; for large sets, only check distance <= 2
                suggestions =
                  if length candidateNames < 100 then
                    pipe candidateNames [
                      (sortOn (levenshtein invalidOptionName))
                      (take 3)
                    ]
                  else
                    pipe candidateNames [
                      # levenshteinAtMost is only fast for distance <= 2
                      (filter (levenshteinAtMost 2 invalidOptionName))
                      (sortOn (levenshtein invalidOptionName))
                      (take 3)
                    ];
                suggestion =
                  if suggestions == [ ] then
                    ""
                  else if length suggestions == 1 then
                    "\n\nDid you mean `${showOption (absInvalidOptionParent ++ [ (head suggestions) ])}'?"
                  else
                    "\n\nDid you mean ${
                      concatStringsSep ", " (
                        map (s: "`${showOption (absInvalidOptionParent ++ [ s ])}'") (init suggestions)
                      )
                    } or `${showOption (absInvalidOptionParent ++ [ (last suggestions) ])}'?";
              in
              "The option `${optText}' does not exist. Definition values:${defText}${suggestion}";
          in
          if
            attrNames options == [ "_module" ]
          # No options were declared at all (`_module` is built in)
          # but we do have unmatched definitions, and no freeformType (earlier conditions)
          then
            let
              optionName = showOption prefix;
            in
            if optionName == "" then
              throw ''
                ${baseMsg}

                It seems as if you're trying to declare an option by placing it into `config' rather than `options'!
              ''
            else
              throw ''
                ${baseMsg}

                However there are no options defined in `${showOption prefix}'. Are you sure you've
                declared your options properly? This can happen if you e.g. declared your options in `types.submodule'
                under `config' rather than `options'.
              ''
          else
            throw baseMsg
        else
          null;

      checked = seq checkUnmatched;

      extendModules =
        extendArgs@{
          modules ? [ ],
          specialArgs ? { },
          prefix ? [ ],
        }:
        evalModules (
          evalModulesArgs
          // {
            modules = regularModules ++ modules;
            specialArgs = evalModulesArgs.specialArgs or { } // specialArgs;
            prefix = extendArgs.prefix or evalModulesArgs.prefix or [ ];
          }
        );

      type = types.submoduleWith {
        inherit modules specialArgs class;
      };

      result = withWarnings {
        _type = "configuration";
        options = checked options;
        config = checked (removeAttrs config [ "_module" ]);
        _module = checked (config._module);
        graph = (doCollect { }).graph;
        inherit extendModules type class;
      };
    in
    result;

  # collectModules :: (class: String) -> (modulesPath: String) -> (modules: [ Module ]) -> (args: Attrs) -> ModulesTree
  #
  # Collects all modules recursively through `import` statements, filtering out
  # all modules in disabledModules.
  collectModules =
    class: modulesPath: initialModules: args:
    let
      applyModuleArgs' = applyModuleArgs args;

      # loadModule :: (m: Module) -> (fallbackKey: String) -> (fallbackFile: String) -> LoadedModule
      #
      # Like unifyModuleSyntax, but also imports paths and calls functions if necessary
      # Partially applied where possible, to save on function calls.
      loadModule =
        m:
        if isFunction m then
          fallbackKey: unifyModuleSyntax' (applyModuleArgs' fallbackKey m) fallbackKey
        else if isAttrs m then
          if m._type or "module" == "module" then
            unifyModuleSyntax' m
          else if m._type == "if" || m._type == "override" then
            loadModule { config = m; }
          else
            fallbackKey: fallbackFile:
            throw (
              messages.not_a_module {
                inherit fallbackFile;
                value = m;
                _type = m._type;
                expectedClass = class;
                prefix = args._prefix;
              }
            )
        else if isList m then
          fallbackKey: fallbackFile:
          let
            defs = [
              {
                file = fallbackFile;
                value = m;
              }
            ];
          in
          throw "Module imports can't be nested lists. Perhaps you meant to remove one level of lists? Definitions: ${showDefs defs}"
        else
          _: _:
          let
            contents = import m;
            path = (toString m);
          in
          unifyModuleSyntax' (
            if isFunction contents then applyModuleArgs' path contents else contents
          ) path path;

      throwClassMismatch =
        m:
        throw ''
          The module `${m._file or m.key}` (class: ${lib.strings.escapeNixString m._class}) cannot be imported into a module evaluation that expects class ${lib.strings.escapeNixString class}.

          Help:
          - Ensure that you are importing the correct module.
          - Verify that the module's `_class`, ${lib.strings.escapeNixString m._class} matches the expected `class` ${lib.strings.escapeNixString class}.
          - If you are using a custom class, make sure it is correctly defined and used consistently across your modules.
        '';

      # isDisabled :: String -> [ { disabled, file } ] -> StructuredModule -> bool
      #
      # Figures out whether a `StructuredModule` is disabled.
      isDisabled =
        modulesPath: disabledList:
        let
          moduleKey =
            file: m:
            if isString m then
              if substring 0 1 m == "/" then m else toString modulesPath + "/" + m

            else if isConvertibleWithToString m then
              if m ? key && m.key != toString m then
                throw "Module `${file}` contains a disabledModules item that is an attribute set that can be converted to a string (${toString m}) but also has a `.key` attribute (${m.key}) with a different value. This makes it ambiguous which module should be disabled."
              else
                toString m

            else if m ? key then
              m.key

            else if isAttrs m then
              throw "Module `${file}` contains a disabledModules item that is an attribute set, presumably a module, that does not have a `key` attribute. This means that the module system doesn't have any means to identify the module that should be disabled. Make sure that you've put the correct value in disabledModules: a string path relative to modulesPath, a path value, or an attribute set with a `key` attribute."
            else
              throw "Each disabledModules item must be a path, string, or a attribute set with a key attribute, or a value supported by toString. However, one of the disabledModules items in `${toString file}` is none of that, but is of type ${typeOf m}.";

          disabledKeys = concatMap ({ file, disabled }: map (moduleKey file) disabled) disabledList;
        in
        structuredModule: elem structuredModule.key disabledKeys;

      collectStructuredModules =
        {
          _file,
          key,
          imports,
          ...
        }:
        let
          modules = genList (
            i:
            let
              module = loadModule (elemAt imports i) "${key}:anon-${toString (i + 1)}" _file;
            in
            if class != null && module._class != null && module._class != class then
              throwClassMismatch module
            else if module.imports == [ ] then
              # can't recurse deeper
              {
                key = module.key;
                module = module;
                modules = [ ];
                ${if module.disabledModules != [ ] then "disabled" else null} = [
                  {
                    file = module._file;
                    disabled = module.disabledModules;
                  }
                ];
              }
            else
              let
                collectedImports = collectStructuredModules module;
              in
              {
                key = module.key;
                module = module;
                modules = collectedImports.modules;
                disabled =
                  if module.disabledModules != [ ] then
                    [
                      {
                        file = module._file;
                        disabled = module.disabledModules;
                      }
                    ]
                    ++ collectedImports.disabled
                  else
                    collectedImports.disabled;
              }
          ) (length imports);
        in
        {
          disabled = concatLists (catDisabled modules);
          inherit modules;
        };

      # filterModules :: String -> { disabled, modules } -> [ Module ]
      #
      # Filters a structure as emitted by collectStructuredModules by removing all disabled
      # modules recursively. It returns the final list of unique-by-key modules
      filterModules =
        modulesPath:
        { disabled, modules }:
        let
          isDisabledModule = isDisabled modulesPath disabled;
          keyFilter = filter (attrs: !isDisabledModule attrs);
        in
        catModules (
          genericClosure (
            if disabled == [ ] then
              {
                startSet = modules;
                operator = attrs: attrs.modules;
              }
            else
              {
                startSet = keyFilter modules;
                operator = attrs: keyFilter attrs.modules;
              }
          )
        );

      toGraph =
        modulesPath:
        { disabled, modules }:
        let
          isDisabledModule = isDisabled modulesPath disabled;

          toModuleGraph = structuredModule: {
            disabled = isDisabledModule structuredModule;
            key = structuredModule.key;
            file = structuredModule.module._file;
            imports = map toModuleGraph structuredModule.modules;
          };
        in
        map toModuleGraph (filter (x: x.key != "lib/modules.nix") modules);
    in
    {
      modules = filterModules modulesPath (collectStructuredModules {
        _file = unknownModule;
        key = "";
        imports = initialModules;
      });
      # Intentionally not shared with `modules` above: this allows
      # the return value of `collectStructuredModules`
      # to be garbage collected after `filterModules` returns.
      graph = toGraph modulesPath (collectStructuredModules {
        _file = unknownModule;
        key = "";
        imports = initialModules;
      });
    };

  setDefaultModuleLocation = file: m: {
    _file = file;
    imports = [ m ];
  };

  unifyModuleSyntax' =
    let
      attrsToRemove = [
        "_class"
        "_file"
        "key"
        "disabledModules"
        "imports"
        "options"
        "config"
        "meta"
        "freeformType"
      ];
      shorthandAttrsToRemove = [
        "_class"
        "_file"
        "key"
        "disabledModules"
        "require"
        "imports"
        "freeformType"
      ];
    in
    m: key: file:
    let
      addMeta =
        config:
        if m ? meta then
          mkMerge [
            config
            { meta = m.meta; }
          ]
        else
          config;
      addFreeformType =
        config:
        if m ? freeformType then
          mkMerge [
            config
            { _module.freeformType = m.freeformType; }
          ]
        else
          config;
    in
    if m ? config || m ? options then
      if removeAttrs m attrsToRemove != { } then
        let
          badAttrs = removeAttrs m attrsToRemove; # Recompute for the error message
        in
        throw "Module `${key}' has an unsupported attribute `${head (attrNames badAttrs)}'. This is caused by introducing a top-level `config' or `options' attribute. Add configuration attributes immediately on the top level instead, or move all of them (namely: ${toString (attrNames badAttrs)}) into the explicit `config' attribute."
      else
        {
          _file = toString m._file or file;
          _class = m._class or null;
          key = toString m.key or key;
          disabledModules = m.disabledModules or [ ];
          imports = m.imports or [ ];
          options = m.options or { };
          config =
            if m ? meta || m ? freeformType then
              addFreeformType (addMeta (m.config or { }))
            else
              m.config or { };
        }
    else
    # shorthand syntax
    if !isAttrs m then
      throw "module ${file} (${key}) does not look like a module."
    else
      {
        _file = toString m._file or file;
        _class = m._class or null;
        key = toString m.key or key;
        disabledModules = m.disabledModules or [ ];
        imports = m.require or [ ] ++ m.imports or [ ];
        options = { };
        config =
          if m ? freeformType then
            addFreeformType (removeAttrs m shorthandAttrsToRemove)
          else
            removeAttrs m shorthandAttrsToRemove;
      };

  # Module arguments are resolved in a strict manner when attribute set
  # deconstruction is used.  As the arguments are now defined with the
  # config._module.args option, the strictness used on the attribute
  # set argument would cause an infinite loop, if the result of the
  # option is given as argument.
  #
  # To work-around the strictness issue on the deconstruction of the
  # attributes set argument, we create a new attribute set which is
  # constructed to satisfy the expected set of attributes.  Thus calling
  # a module will resolve strictly the attributes used as argument but
  # not their values.  The values are forwarding the result of the
  # evaluation of the option.
  applyModuleArgs =
    args@{ config, ... }:
    key: f:
    f (
      # Note: we append in the opposite order such that we can add an error
      # context on the explicit arguments of "args" too. This update
      # operator is used to make the "args@{ ... }: with args.lib;" notation
      # works.
      args
      // mapAttrs (
        name: _:
        addErrorContext ''while evaluating the module argument `${name}' in "${key}":'' (
          args.${name} or (addErrorContext
            "noting that argument `${name}` is not externally provided, so querying `_module.args` instead, requiring `config`"
            config._module.args.${name}
          )
        )
      ) (functionArgs f)
    );

  # Push down the properties of a definition's value. In the common case
  # of no property to push down, the definition is reused as-is.
  pushDownDefinitions = concatMap (
    { file, value }@def:
    if value ? _type then map (value: { inherit file value; }) (pushDownProperties value) else [ def ]
  );

  mergeModules =
    prefix: modules:
    mergeModules' prefix modules (
      concatMap (
        { _file, config, ... }:
        # Fast path for the common case of no property to push down.
        if config ? _type then
          map (value: {
            file = _file;
            inherit value;
          }) (pushDownProperties config)
        else
          [
            {
              file = _file;
              value = config;
            }
          ]
      ) modules
    );

  mergeModules' =
    let
      catUnmatched = catAttrs "unmatchedDefns";
      # Convert an option tree decl to a submodule option decl
      optionTreeToOption =
        decl:
        if decl.options._type or null == "option" then
          decl
        else
          decl
          // {
            options = mkOption {
              type = types.submoduleWith {
                modules = [ { options = decl.options; } ];
                # `null` is not intended for use by modules. It is an internal
                # value that means "whatever the user has declared elsewhere".
                # This might become obsolete with https://github.com/NixOS/nixpkgs/issues/162398
                shorthandOnlyDefinesConfig = null;
              };
            };
          };
    in
    prefix: modules: configs:
    let
      # an attrset 'name' => results from all submodules that declare `name'.
      resultsByName =
        zipAttrsWith
          (
            name: decls:
            # We're descending into attribute `name'.
            # Fast path for the overwhelmingly common case: a single option declaration.
            if length decls == 1 && (head decls).options._type or null == "option" then
              {
                matchedOptions = evalSingleOptionDecl (prefix ++ [ name ]) (head decls) (
                  rawDefinitionsByName.${name} or [ ]
                );
              }
            else
              let
                loc = prefix ++ [ name ];
                isOptionDecl =
                  m:
                  m.options ? _type
                  && (m.options._type == "option" || throwDeclarationTypeError loc m.options._type m._file);
              in
              if all isOptionDecl decls then
                {
                  matchedOptions = evalOptionValue loc (mergeOptionDecls loc decls) (
                    rawDefinitionsByName.${name} or [ ]
                  );
                }
              # This may look like duplicate computations are performed,
              # but testing with a minimal NixOS config (defined below):
              #
              # 1. In 87% of cases, the fast path above applies
              # 2. In 12% of cases, there's only one decl and we short-circuit
              # 3. In another 1% of cases, we loop again and short-circuit when
              #    any isOptionDecl decls` fails
              # 4. In the final case, we pass the `any` and have to refilter.
              #    This only triggers in 2 of the 50000 calls to this function.
              #
              # The minimal config was defined with this expression:
              #
              # let nixos = import ./nixos/lib/eval-config.nix {
              #   modules = [
              #     ./nixos/modules/profiles/minimal.nix
              #     {
              #       fileSystems."/" = {
              #         device = "/dev/sda1";
              #         fsType = "ext4";
              #       };
              #       boot.loader.grub.devices = [ "/dev/sda" ];
              #     }
              #   ];
              # }; in nixos.config.system.build.toplevel
              else if length decls != 1 && any isOptionDecl decls then
                let
                  optionDecls = filter isOptionDecl decls;
                in
                if
                  all (x: x.options.type.name or null == "submodule") optionDecls
                # Raw options can only be merged into submodules. Merging into
                # attrsets might be nice, but ambiguous. Suppose we have
                # attrset as a `attrsOf submodule`. User declares option
                # attrset.foo.bar, this could mean:
                #  a. option `bar` is only available in `attrset.foo`
                #  b. option `foo.bar` is available in all `attrset.*`
                #  c. reject and require "<name>" as a reminder that it behaves like (b).
                #  d. magically combine (a) and (c).
                # All of the above are merely syntax sugar though.
                then
                  {
                    matchedOptions = evalOptionValue loc (mergeOptionDecls loc (map optionTreeToOption decls)) (
                      rawDefinitionsByName.${name} or [ ]
                    );
                  }
                else
                  let
                    nonOptions = filter (m: m.options._type or null != "option") decls;
                  in
                  throw "The option `${showOption loc}' in module `${(head optionDecls)._file}' would be a parent of the following options, but its type `${
                    (head optionDecls).options.type.description or "<no description>"
                  }' does not support nested options.\n${showRawDecls loc nonOptions}"
              else
                let
                  # The definitions of 'name' with properties pushed down one level.
                  nested = mergeModules' loc decls (
                    if rawDefinitionsByName ? ${name} then pushDownDefinitions rawDefinitionsByName.${name} else [ ]
                  );
                in
                {
                  matchedOptions = nested.matchedOptions;
                  # Prefix here rather than in the parent, so that the parent can
                  # concatenate the (mostly empty) lists without a function call per name.
                  unmatchedDefns =
                    if nested.unmatchedDefns == [ ] then
                      [ ]
                    else
                      map (def: def // { prefix = [ name ] ++ def.prefix; }) nested.unmatchedDefns;
                }
          )
          (
            map (
              { _file, options, ... }:
              if !(isAttrs options) then
                throw ''
                  An option declaration for `${concatStringsSep "." prefix}' has type
                  `${typeOf options}' rather than an attribute set.
                  Did you mean to define this outside of `options'?
                ''
              else
                mapAttrs (n: option: {
                  inherit _file;
                  pos = unsafeGetAttrPos n options;
                  options = option;
                }) options
            ) modules
          );

      # extract the definitions for each loc
      rawDefinitionsByName = zipAttrs (
        map (
          { file, value }:
          if isAttrs value then
            mapAttrs (n: v: {
              inherit file;
              value = v;
            }) value
          else
            throw (
              messages.non_attrs_config {
                inherit file prefix;
                config = value;
              }
            )
        ) configs
      );
    in
    {
      matchedOptions = mapAttrs (n: v: v.matchedOptions) resultsByName;

      unmatchedDefns =
        if configs == [ ] then
          # When no config values exist, there can be no unmatched config, so
          # we short circuit and avoid evaluating more _options_ than necessary.
          [ ]
        else
          let
            # Definitions for the current prefix that don't have a matching option
            rawUnmatched = removeAttrs rawDefinitionsByName (attrNames resultsByName);
          in
          if rawUnmatched == { } then
            concatLists (catUnmatched (attrValues resultsByName))
          else
            # Interleave by name, to keep the order stable.
            concatLists (
              attrValues (
                mapAttrs (n: v: v.unmatchedDefns or [ ]) resultsByName
                # Set this so we know when the definition first left unmatched territory
                // mapAttrs (name: map (def: def // { prefix = [ name ]; })) rawUnmatched
              )
            );
    };

  throwDeclarationTypeError =
    loc: actualTag: file:
    let
      name = lib.strings.escapeNixIdentifier (lib.lists.last loc);
      path = showOption loc;
      depth = length loc;

      paragraphs = [
        "In module ${file}: expected an option declaration at option path `${path}` but got an attribute set with type ${actualTag}"
      ]
      ++ optional (actualTag == "option-type") ''
        When declaring an option, you must wrap the type in a `mkOption` call. It should look somewhat like:
            ${comment}
            ${name} = lib.mkOption {
              description = ...;
              type = <the type you wrote for ${name}>;
              ...
            };
      '';

      # Ideally we'd know the exact syntax they used, but short of that,
      # we can only reliably repeat the last. However, we repeat the
      # full path in a non-misleading way here, in case they overlook
      # the start of the message. Examples attract attention.
      comment = optionalString (depth > 1) "\n    # ${showOption loc}";
    in
    throw (concatStringsSep "\n\n" paragraphs);

  mergeOptionDecls =
    loc: decls:
    fixupOptionType loc (
      foldl'
        (
          res:
          {
            options,
            _file,
            pos ? null,
            ...
          }:
          let
            typeSet =
              if res ? type && options ? type then
                let
                  mergedType = res.type.typeMerge options.type.functor;
                in
                if mergedType != null then
                  {
                    type = mergedType;
                  }
                else
                  # Keep in sync with the same error below!
                  throw
                    "The option `${showOption loc}' in `${_file}' is already declared in ${showFiles res.declarations}."
              else
                { };
          in
          if
            (res ? default && options ? default)
            || (res ? example && options ? example)
            || (res ? description && options ? description)
            || (res ? apply && options ? apply)
          then
            # Keep in sync with the same error above!
            throw
              "The option `${showOption loc}' in `${_file}' is already declared in ${showFiles res.declarations}."
          else
            options
            // res
            // {
              declarations = res.declarations ++ [ _file ];
              # In the case of modules that are generated dynamically, we won't
              # have exact declaration lines; fall back to just the file being
              # evaluated.
              declarationPositions =
                res.declarationPositions
                ++ (
                  if pos != null then
                    [ pos ]
                  else
                    [
                      {
                        file = _file;
                        line = null;
                        column = null;
                      }
                    ]
                );
              options =
                if options.type.getSubModules or null != null then
                  map (setDefaultModuleLocation _file) options.type.getSubModules ++ res.options
                else
                  res.options;
            }
            // typeSet
        )
        {
          inherit loc;
          declarations = [ ];
          declarationPositions = [ ];
          options = [ ];
        }
        decls
    );

  # evalOptionValue loc (mergeOptionDecls loc [ decl ]) defs,
  # but with a single attribute set update. Keep in sync with evalOptionValue.
  evalSingleOptionDecl =
    loc:
    {
      _file,
      pos,
      options,
    }:
    defs:
    let
      type =
        if options.type.getSubModules or null != null then
          options.type.substSubModules (map (setDefaultModuleLocation _file) options.type.getSubModules)
        else
          options.type or types.unspecified;
      defs' =
        if options ? default then
          [
            {
              file = _file;
              value = mkOptionDefault options.default;
            }
          ]
          ++ defs
        else
          defs;
      res =
        if options.readOnly or false && length defs' > 1 then
          throwReadOnly loc type defs'
        else
          mergeDefinitions loc type defs';

      opt = options // {
        inherit loc type;
        declarations = [ _file ];
        declarationPositions = [
          (
            if pos != null then
              pos
            else
              {
                file = _file;
                line = null;
                column = null;
              }
          )
        ];
        options = [ ];
        value = addErrorContext "while evaluating the option `${showOption loc}':" (
          if options ? apply then options.apply res.mergedValue else res.mergedValue
        );
        highestPrio = res.defsFinal'.highestPrio;
        definitions = catValues res.defsFinal;
        files = catFiles res.defsFinal;
        definitionsWithLocations = res.defsFinal;
        isDefined = res.isDefined;
        valueMeta = res.checkedAndMerged.valueMeta;
        __toString = _: showOption loc;
      };
    in
    if type.deprecationMessage != null then
      warn "The type `types.${type.name}' of option `${showOption loc}' defined in ${showFiles opt.declarations} is deprecated. ${type.deprecationMessage}" opt
    else
      opt;

  evalOptionValue =
    loc: opt: defs:
    let
      # Add in the default value for this option, if any.
      defs' =
        if opt ? default then
          [
            {
              file = head opt.declarations;
              value = mkOptionDefault opt.default;
            }
          ]
          ++ defs
        else
          defs;

      # Handle properties, check types, and merge everything together.
      res =
        if opt.readOnly or false && length defs' > 1 then
          throwReadOnly loc opt.type defs'
        else
          mergeDefinitions loc opt.type defs';
    in
    (
      if opt.type.deprecationMessage != null then
        warn "The type `types.${opt.type.name}' of option `${showOption loc}' defined in ${showFiles opt.declarations} is deprecated. ${opt.type.deprecationMessage}" opt
      else
        opt
    )
    // {
      value = addErrorContext "while evaluating the option `${showOption loc}':" (
        # Apply the 'apply' function to the merged value. This allows options to
        # yield a value computed from the definitions
        if opt ? apply then opt.apply res.mergedValue else res.mergedValue
      );
      highestPrio = res.defsFinal'.highestPrio;
      definitions = catValues res.defsFinal;
      files = catFiles res.defsFinal;
      definitionsWithLocations = res.defsFinal;
      isDefined = res.isDefined;
      valueMeta = res.checkedAndMerged.valueMeta;
      # This allows options to be correctly displayed using `${options.path.to.it}`
      __toString = _: showOption loc;
    };

  throwReadOnly =
    loc: type: defs:
    let
      # For a better error message, evaluate all readOnly definitions as
      # if they were the only definition.
      separateDefs = map (
        def:
        def
        // {
          value = (mergeDefinitions loc type [ def ]).mergedValue;
        }
      ) defs;
    in
    throw "The option `${showOption loc}' is read-only, but it's set multiple times. Definition values:${showDefs separateDefs}";

  # Throws an error for a type using an ad-hoc `type // { check }` override.
  throwNoV2MergeCoherence =
    loc: type:
    throw ''
      The option `${showOption loc}' has a type `${type.description}' that uses
      an ad-hoc `type // { check = ...; }' override, which is incompatible with
      the v2 merge mechanism.

      Please use `lib.types.addCheck` instead of `type // { check }' to add
      custom validation. For example:

        lib.types.addCheck baseType (value: /* your check */)

      instead of:

        baseType // { check = value: /* your check */; }

      Alternatively, this message may also occur as false positive when mixing Nixpkgs
      versions, if one Nixpkgs is between 83fed2e6..58696117 (Aug 28 - Oct 28 2025)
    '';

  # Merge definitions of a value of a given type.
  mergeDefinitions = loc: type: defs: rec {
    defsFinal' =
      # Fast path: the overwhelming majority of options have exactly one
      # definition whose value carries no property wrapper
      # (mkIf/mkMerge/mkOverride/mkOrder/definition). In that case the
      # discharge/filter/sort pipeline below is a no-op but still allocates
      # several intermediate lists and closures. Detect it up front and hand the
      # original singleton straight to the type merge.
      if
        length defs == 1
        && addErrorContext "while evaluating definitions from `${(head defs).file}':" (
          !(head defs).value ? _type
        )
      then
        {
          values = defs;
          highestPrio = defaultOverridePriority;
        }
      else
        let
          # Process mkMerge and mkIf properties.
          defsNormalized = concatMap (
            { file, value, ... }@def:
            addErrorContext "while evaluating definitions from `${file}':" (
              if value ? _type then
                map (
                  v:
                  if v._type or null == "definition" then
                    v
                  else
                    {
                      inherit file;
                      value = v;
                    }
                ) (dischargeProperties value)
              else
                [
                  def
                ]
            )
          ) defs;

          # Process mkOverride properties.
          defsFiltered = filterOverrides' defsNormalized;
        in
        {
          values =
            # Sort mkOrder properties.
            if any (def: def.value._type or "" == "order") defsFiltered.values then
              sortProperties defsFiltered.values
            else
              defsFiltered.values;
          highestPrio = defsFiltered.highestPrio;
        };
    defsFinal = defsFinal'.values;

    # Type-check the remaining definitions, and merge them. Or throw if no definitions.
    mergedValue =
      if isDefined then
        if type.merge ? v2 then
          # check and merge share the same closure
          # .headError is either not-present, null, or a string describing the error
          if checkedAndMerged.headError or null != null then
            throw "A definition for option `${showOption loc}' is not of type `${type.description}'. TypeError: ${checkedAndMerged.headError.message}"
          else
            checkedAndMerged.value
        else if all (def: type.check def.value) defsFinal then
          type.merge loc defsFinal
        else
          let
            allInvalid = filter (def: !type.check def.value) defsFinal;
          in
          throw "A definition for option `${showOption loc}' is not of type `${type.description}'. Definition values:${showDefs allInvalid}"
      else if type.emptyValue ? value then
        type.emptyValue.value
      else
        # (nixos-option detects this specific error message and gives it special
        # handling.  If changed here, please change it there too.)
        throw
          "The option `${showOption loc}' was accessed but has no value defined. Try setting the option.";

    checkedAndMerged =
      (
        # This function (which is immediately applied) checks that type.merge
        # returns the proper attrset.
        # Once use of the merge.v2 feature has propagated, consider removing this
        # for an estimated one thousandth performance improvement (NixOS by nr.thunks).
        {
          headError,
          value,
          valueMeta,
        }@args:
        args
      )
        (
          if type.merge ? v2 then
            if type.check.isV2MergeCoherent or false then
              let
                r = type.merge.v2 {
                  inherit loc;
                  defs = defsFinal;
                };
              in
              r
              // {
                valueMeta = r.valueMeta // {
                  _internal = {
                    inherit type;
                  };
                };
              }
            else
              throwNoV2MergeCoherence loc type
          else
            {
              headError = null;
              value = mergedValue;
              valueMeta = { };
            }
        );

    isDefined = defsFinal != [ ];

    optionalValue = if isDefined then { value = mergedValue; } else { };
  };

  pushDownProperties =
    let
      pushDownContent =
        f: content:
        if content ? _type then
          map (
            val:
            if isAttrs val then
              mapAttrs f val
            else
              # This does not actually work, since arriving here means we have e.g.
              # (lib.mkIf cond nonAttrs), while an attrset is expected. However,
              # avoiding the mapAttrs call here gives better errors later.
              val
          ) (pushDownProperties content)
        else if isAttrs content then
          # Equivalent to the above `map`, but prevents extra primops and
          # function calls on the hot path.
          [ (mapAttrs f content) ]
        else
          # See above comment on `lib.mkIf cond nonAttrs`
          [ content ];
    in
    cfg:
    if cfg ? _type then
      if cfg._type == "if" then
        pushDownContent (_: mkIf cfg.condition) cfg.content
      else if cfg._type == "merge" then
        concatMap pushDownProperties cfg.contents
      else if cfg._type == "override" then
        pushDownContent (_: mkOverride cfg.priority) cfg.content
      # FIXME: handle mkOrder?
      else
        [ cfg ]
    else
      [ cfg ];

  dischargeProperties =
    def:
    if def ? _type then
      if def._type == "if" then
        if def.condition == true then
          dischargeProperties def.content
        else if def.condition == false then
          [ ]
        else
          throw "`mkIf' called with a non-Boolean condition"
      else if def._type == "merge" then
        concatMap dischargeProperties def.contents
      else
        [ def ]
    else
      [ def ];

  filterOverrides' =
    let
      getPrio =
        def: if def.value._type or "" == "override" then def.value.priority else defaultOverridePriority;
      strip =
        def: if def.value._type or "" == "override" then def // { value = def.value.content; } else def;
    in
    defs:
    # Optimize for the singleton case, equivalent to the `else` clause.
    if length defs == 1 then
      {
        values = map strip defs;
        highestPrio = getPrio (head defs);
      }
    else
      let
        highestPrio = foldl' (prio: def: min (getPrio def) prio) 9999 defs;
      in
      {
        values = concatMap (def: if getPrio def == highestPrio then [ (strip def) ] else [ ]) defs;
        inherit highestPrio;
      };

  sortProperties =
    defs:
    let
      strip =
        def:
        if def.value._type or "" == "order" then
          def
          // {
            value = def.value.content;
            priority = def.value.priority;
          }
        else
          def;
      defs' = map strip defs;
      compare = a: b: (a.priority or defaultOrderPriority) < (b.priority or defaultOrderPriority);
    in
    sort compare defs';

  # This calls substSubModules, whose entire purpose is only to ensure that
  # option declarations in submodules have accurate position information.
  # mergeOptionDecls already applies it.
  fixupOptionType =
    loc: opt:
    # With no submodules left to substitute, there's nothing to fix up.
    # This makes fixupOptionType idempotent.
    if opt.type.getSubModules or null == null || opt.options or [ ] == [ ] then
      if opt ? type then opt else opt // { type = types.unspecified; }
    else
      opt
      // {
        type = opt.type.substSubModules opt.options;
        options = [ ];
      };

  mkIf = condition: content: {
    _type = "if";
    inherit condition content;
  };

  mkMerge = contents: {
    _type = "merge";
    inherit contents;
  };

  mkOverride = priority: content: {
    _type = "override";
    inherit priority content;
  };

  mkOptionDefault = mkOverride 1500;

  mkDefault = mkOverride 1000;

  defaultOverridePriority = 100;

  mkForce = mkOverride 50;

  mkOrder = priority: content: {
    _type = "order";
    inherit priority content;
  };

  mkBefore = mkOrder 500;

  defaultOrderPriority = 1000;

  mkAfter = mkOrder 1500;

  messages =
    let
      inherit (lib.strings) concatMapStringsSep escapeNixString trim;
      into_fallback_file_maybe =
        file:
        optionalString (
          file != null && file != unknownModule
        ) ", while trying to load a module into ${toString file}";

      into_prefix_maybe =
        prefix:
        optionalString (prefix != [ ]) ", while trying to load a module into ${code (showOption prefix)}";

      lines = concatMapStringsSep "\n" trim;

      paragraphs = concatMapStringsSep "\n\n" trim;

      optionalMatch =
        cases: value: if isString value && cases ? ${value} then [ cases.${value} ] else [ ];

      # esc = builtins.fromJSON "\"\\u001b\"";
      esc = builtins.fromJSON "\"\\u001b\"";
      # Bold purple for warnings
      warn = s: "${esc}[1;35m${s}${esc}[0m";
      # Bold green for suggestions
      good = s: "${esc}[1;32m${s}${esc}[0m";
      # Bold, default color for code
      code = s: "${esc}[1m${s}${esc}[0m";

    in
    {
      # TODO: I have my doubts that this error would occur when option definitions are not matched.
      #       The implementation of this check used to be tied to a superficially similar check for
      #       options, so maybe that's why this is here.
      non_attrs_config =
        {
          file,
          config,
          prefix,
        }:
        ''
          In module `${file}', you're trying to define a value of type `${typeOf config}'
          rather than an attribute set for the option
          `${concatStringsSep "." prefix}'!

          This usually happens if `${concatStringsSep "." prefix}' has option
          definitions inside that are not matched. Please check how to properly define
          this option by e.g. referring to `man 5 configuration.nix'!
        '';

      not_a_module =
        {
          fallbackFile,
          value,
          _type,
          expectedClass ? null,
          prefix,
        }:
        paragraphs (
          [
            ''
              Expected a module, but found a value of type ${warn (escapeNixString _type)}${into_fallback_file_maybe fallbackFile}${into_prefix_maybe prefix}.
              A module is typically loaded by adding it to the ${code "imports = [ ... ];"} attribute of an existing module, or in the ${code "modules = [ ... ];"} argument of various functions.
              Please make sure that each of the list items is a module, and not a different kind of value.
            ''
          ]
          ++ (optionalMatch {
            "configuration" = trim ''
              If you really mean to import this configuration, instead please only import the modules that make up the configuration.
              You may have to create a `let` binding, file or attribute to give yourself access to the relevant modules.
              While loading a configuration into the module system is a very sensible idea, it can not be done cleanly in practice.
            '';
            # ^^ Extended explanation: That's because a finalized configuration is more than just a set of modules. For instance, it has its own `specialArgs` that, by the nature of `specialArgs` can't be loaded through `imports` or the the `modules` argument. So instead, we have to ask you to extract the relevant modules and use those instead. This way, we keep the module system comparatively simple, and hopefully avoid a bad surprise down the line.

            "flake" = lines (
              [
                (trim ''
                  Perhaps you forgot to select an attribute name?
                  Instead of, for example,
                      ${warn "inputs.someflake"}
                  you need to write something like
                      ${warn "inputs.someflake"}${
                        if expectedClass == null then
                          good ".modules.someApp.default"
                        else
                          good ".modules.${expectedClass}.default"

                      }
                '')
              ]
              ++ optionalMatch {
                # We'll add no more than 5 custom suggestions here.
                # Please switch to `.modules.${class}` in your Module System application.
                "nixos" = trim ''
                  or
                      ${warn "inputs.someflake"}${good ".nixosModules.default"}
                '';
                "darwin" = trim ''
                  or
                      ${warn "inputs.someflake"}${good ".darwinModules.default"}
                '';
              } expectedClass
            );
          } _type)
        );
    };
}
