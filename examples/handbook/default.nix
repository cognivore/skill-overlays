{ pkgs, lib }:
lib.build {
  inherit pkgs;
  src = ../plugin;
  name = "field-guide-handbook";
  overlays = [ (lib.replaceTree ../site/files) ];
  project = {
    id = "docs/handbook";
    manifest = ./overrides.toml;
  };
}
