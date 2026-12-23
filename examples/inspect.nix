let
  o = import ../lib;
  target = "skills/write-guide/references/style.md";
  files = o.plan {
    src = ./plugin;
    overlays = [
      (o.replace target ./editorial/style.md)
      (o.append target ./site/terminology.md)
    ];
  };
in
map (
  path: builtins.baseNameOf (builtins.dirOf path) + "/" + builtins.baseNameOf path
) files.${target}
