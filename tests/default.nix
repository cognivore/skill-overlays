{
  lib,
  pkgs,
  examples,
}:
let
  extra = ./suffix.txt;
  bytes = ./files + "/with space.bin";
in
{
  inherit (examples) base editorial handbook;
  site = examples.default;
  expanded = lib.build {
    inherit pkgs;
    src = ../examples/plugin;
    overlays = [
      (lib.extendTree "skills/review-guide" ./expanded)
      (lib.append "skills/review-guide/references/print.md" extra)
    ];
  };
  plans = import ./plans.nix { inherit lib pkgs; };
  protected = import ./projects { inherit lib pkgs; };
  mixed = lib.build {
    inherit pkgs;
    name = "mixed-files";
    src = ./files;
    overlays = [
      (lib.append "with space.bin" extra)
      (lib.append "notes" extra)
      (lib.replace "notes" bytes)
      (lib.append "empty" extra)
      (lib.replace ".plugin/metadata" extra)
      (lib.append ".plugin/metadata" extra)
    ];
  };
}
