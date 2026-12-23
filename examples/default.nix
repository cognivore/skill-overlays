{ pkgs, lib }:
let
  src = ./plugin;
  editorial = [
    (lib.replace "skills/write-guide/references/style.md" ./editorial/style.md)
    (lib.appendix "write-guide" ./editorial/voice.md)
  ];
  site = editorial ++ [
    (lib.replaceTree ./site/files)
    (lib.append "skills/write-guide/references/style.md" ./site/terminology.md)
    (lib.appendix "write-guide" ./site/stack.md)
  ];
  make =
    name: overlays:
    lib.build {
      inherit
        pkgs
        src
        name
        overlays
        ;
    };
in
{
  base = make "field-guide" [ ];
  editorial = make "field-guide-editorial" editorial;
  default = make "field-guide-site" site;
  handbook = import ./handbook { inherit pkgs lib; };
}
