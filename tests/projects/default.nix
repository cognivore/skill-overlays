{ lib, pkgs }:
let
  src = ../../examples/plugin;
  path = "skills/publish-guide/SKILL.md";
  tag = "skills/publish-guide/.no-silver-bullet";
  ordinary = "skills/review-guide/SKILL.md";
  web = {
    id = "docs/web";
    manifest = ./web.toml;
  };
  check = args: lib.plan ({ inherit src; } // args);
  # This is what a glob becomes once a caller expands it into exact names.
  allSkills =
    _final: prev:
    builtins.mapAttrs (_: _: [ ./web.md ]) (
      builtins.removeAttrs prev (
        builtins.filter (name: builtins.baseNameOf name != "SKILL.md") (builtins.attrNames prev)
      )
    );
  rejected =
    name: expr:
    if (builtins.tryEval (builtins.deepSeq expr true)).success then
      throw "Expected project protection to reject ${name}. Check the original marker and selector."
    else
      true;
  badLayers = {
    generatedGlob = allSkills;
    wholeTree = lib.replaceTree ./bulk;
    sharedBundle = lib.extendTree "skills" ./bulk/skills;
    newReference = lib.extendTree "skills/publish-guide" ../expanded/references;
    swap = lib.replace path ./web.md;
    raw = lib.append path ./web.md;
    appendix = lib.appendix "publish-guide" ./web.md;
    alterMarker = lib.replace tag ./web.md;
    custom = _final: _prev: { ${path} = [ ./web.md ]; };
  };
  badManifest = [
    ./glob.toml
    ./escape.toml
    ./marker.toml
    ./unknown.toml
    ./collision.toml
    ./all.toml
    ./wrong-scope.toml
  ];
  checkLayer = name: layer: [
    (rejected name (check {
      overlays = [ layer ];
    }))
    (rejected name (check {
      project = web;
      overlays = [ layer ];
    }))
  ];
  hand = check {
    project = {
      id = "docs/handbook";
      manifest = ../../examples/handbook/overrides.toml;
    };
  };
  base = check { };
  untagged = check {
    src = ./bulk;
    overlays = [ allSkills ];
  };
  selected = check {
    project = web;
    overlays = [
      (lib.replace ordinary ../suffix.txt)
      (final: prev: { "plugin.json" = prev.${path} ++ final.${path}; })
    ];
  };
  raw = check {
    project = web // {
      manifest = ./raw.toml;
    };
  };
in
builtins.deepSeq
  [
    (builtins.mapAttrs checkLayer badLayers)
    (map (
      manifest:
      rejected (builtins.baseNameOf manifest) (check {
        project = web // {
          inherit manifest;
        };
      })
    ) badManifest)
    (rejected "wrong project" (check {
      project = web // {
        id = "docs/handbook";
      };
    }))
    (rejected "project pattern" (check {
      project = web // {
        id = "docs/*";
      };
    }))
    (rejected "function as project" (check {
      project = allSkills;
    }))
    (rejected "unsupported tag" (check {
      src = ./bad-tag;
    }))
    (rejected "build with a generated glob"
      (lib.build {
        inherit pkgs src;
        overlays = [ allSkills ];
      }).drvPath
    )
  ]
  (
    if
      selected.${path} == [ ./web.md ]
      && untagged.${path} == [ ./web.md ]
      && untagged.${ordinary} == [ ./web.md ]
      && selected.${tag} == base.${tag}
      && selected.${ordinary} == [ ../suffix.txt ]
      && selected."plugin.json" == base.${path} ++ [ ./web.md ]
      && raw.${path} == base.${path} ++ [ ./web.md ]
      && hand.${path} != selected.${path}
      && base.${path} == [ (src + "/${path}") ]
    then
      pkgs.writeText "project-decisions" "Verified exact project choices and rejection of shared layers.\n"
    else
      throw "A project change crossed scopes or broke final/prev. Inspect the selected file sources."
  )
