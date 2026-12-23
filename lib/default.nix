let
  # A plan maps each plugin-relative file name to a nonempty list of paths.
  # Concatenate the paths in order, without interpreting the file data.
  fail = why: throw "skill-overlays: ${why}";

  isSource =
    value: builtins.isPath value || (builtins.isString value && builtins.substring 0 1 value == "/");

  requireSource =
    role: kind: value:
    if !isSource value then
      fail "${role} needs a Nix path or absolute source path. Check the input to this layer."
    else if !builtins.pathExists value then
      fail "${role} is missing. Supply an existing ${kind} source in the input tree."
    else
      let
        actual = builtins.readFileType value;
      in
      if actual == kind then
        value
      else
        fail "${role} must be a ${kind} source, got ${actual}. Supply a direct path without a link.";

  component =
    name:
    builtins.isString name
    && !builtins.elem name [
      ""
      "."
      ".."
      ".git"
    ]
    && builtins.match "[^/[:cntrl:]]+" name != null;

  # Never concatenate an overlay-supplied key onto a filesystem path.
  scan =
    root:
    let
      walk =
        prefix: dir:
        let
          contents = builtins.removeAttrs (builtins.readDir dir) [ ".git" ];
        in
        builtins.concatMap (
          name:
          let
            key = prefix + name;
            path = dir + "/${name}";
            kind = contents.${name};
          in
          if !component name then
            fail "A file name contains a control character. Rename it before packaging the plugin."
          else if kind == "directory" then
            walk (key + "/") path
          else if kind == "regular" then
            [
              {
                name = key;
                value = [ path ];
              }
            ]
          else
            fail "Cannot package ${key} (${kind}). Use regular files and directories only."
        ) (builtins.attrNames contents);
    in
    builtins.listToAttrs (walk "" (requireSource "Plugin directory" "directory" root));

  edit =
    target: change: _final: prev:
    # A null dynamic attribute name would silently drop the edit in Nix.
    if builtins.isString target && target != "" then
      { ${target} = change prev.${target}; }
    else
      fail "An edit needs a nonempty plugin-relative file name. Specify the file to change.";

  replace = target: source: edit target (_: [ source ]);
  replaceTree =
    dir: _final: _prev:
    scan dir;
  append = target: source: edit target (parts: parts ++ [ source ]);
  appendix =
    skill: source:
    if component skill then
      edit "skills/${skill}/SKILL.md" (
        parts:
        parts
        ++ [
          (builtins.toFile "paragraph-break" "\n\n")
          source
        ]
      )
    else
      fail "An appendix needs one skill directory name. Use append for a custom layout.";

  # Tie the knot only for file values. Overlay keys must be known before final.
  # Validate even entries hidden by a later replacement.
  plan =
    {
      src,
      overlays ? [ ],
    }:
    let
      original = scan src;
      step =
        state: overlay:
        let
          index = state.index + 1;
          label = "Layer ${toString index}";
          edits =
            if builtins.isFunction overlay then
              overlay final state.files
            else
              fail "${label} is not a function. Supply a final: prev: overlay.";
          check =
            name: parts:
            if !(builtins.hasAttr name original) then
              fail "${label} targets an unknown file ${builtins.toJSON name}. Check the path against the base plugin."
            else if !builtins.isList parts || parts == [ ] then
              fail "${label} needs a nonempty list of source paths for ${name}. Use replace or append."
            else
              map (requireSource "${label}, file ${name}" "regular") parts;
          checked =
            if builtins.isAttrs edits then
              builtins.mapAttrs check edits
            else
              fail "${label} must return a set of file edits. Check its final: prev: arguments.";
        in
        {
          inherit index;
          files = state.files // checked;
          validate = builtins.deepSeq state.validate (builtins.deepSeq checked true);
        };
      result = builtins.foldl' step {
        files = original;
        index = 0;
        validate = true;
      } overlays;
      final = result.files;
    in
    if !builtins.isList overlays then
      fail "Expected an ordered list of overlays. Use [] for an unchanged plugin."
    else
      builtins.seq result.validate (builtins.deepSeq final final);

  build =
    {
      pkgs,
      src,
      overlays ? [ ],
      name ? "plugin",
    }:
    let
      files = plan { inherit src overlays; };
      # Use individual store roots, so even input names containing whitespace
      # are safe to pass to concatText. No file contents enter a Nix string.
      snapshot =
        path:
        builtins.path {
          inherit path;
          name = "plugin-file";
        };
      material =
        target: parts:
        builtins.addErrorContext "while assembling plugin file ${target}" (
          if builtins.length parts == 1 then
            snapshot (builtins.head parts)
          else
            pkgs.concatText "plugin-file" (map snapshot parts)
        );
      # Only validated regular files enter this temporary link farm. Copy
      # their contents so the public output works with link-averse loaders.
      staging = pkgs.linkFarm "${name}-sources" (builtins.mapAttrs material files);
    in
    builtins.derivation {
      inherit name;
      system = pkgs.stdenv.buildPlatform.system;
      builder = "${pkgs.buildPackages.coreutils}/bin/cp";
      args = [
        "-RL"
        "--"
        staging
        (builtins.placeholder "out")
      ];
      preferLocalBuild = true;
      allowSubstitutes = false;
    };
in
{
  inherit
    build
    plan
    replace
    replaceTree
    append
    appendix
    ;
}
