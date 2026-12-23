# Project decisions are data supplied by the top-level build, never layers.
{
  fail,
  requireSource,
  component,
  directories,
  addAppendix,
}:
{ original, project }:
let
  marker = ".no-silver-bullet";
  isMarker = path: lower (builtins.baseNameOf path) == marker;
  names = builtins.attrNames;
  exact = fields: x: builtins.isAttrs x && names x == fields;
  literal = s: builtins.isString s && component s && builtins.match "[A-Za-z0-9._-]+" s != null;
  tag =
    path:
    let
      root = builtins.dirOf path;
      text = builtins.readFile (builtins.head original.${path});
    in
    if
      path != "${root}/${marker}"
      || builtins.dirOf root != "skills"
      || !(builtins.hasAttr "${root}/SKILL.md" original)
    then
      fail "${path} must sit beside skills/<name>/SKILL.md. Check the original plugin."
    else if text != "1" && text != "1\n" then
      fail "${path} needs marker version 1. Check the original plugin before building."
    else
      {
        name = root;
        value = true;
      };
  protected = builtins.listToAttrs (map tag (builtins.filter isMarker (names original)));
  # A layer must not slip a case variant into a case-insensitive output.
  chars = s: builtins.genList (n: builtins.substring n 1 s) (builtins.stringLength s);
  lower = builtins.replaceStrings (chars "ABCDEFGHIJKLMNOPQRSTUVWXYZ") (
    chars "abcdefghijklmnopqrstuvwxyz"
  );
  folded = builtins.listToAttrs (
    map (name: {
      name = lower name;
      value = true;
    }) (names protected)
  );
  subject =
    path:
    let
      match = builtins.match "([^/]+/[^/]+)/.+" path;
    in
    if match == null then "" else builtins.head match;

  manifest = requireSource "Project manifest" "regular" project.manifest;
  data = builtins.fromTOML (builtins.readFile manifest);
  validId =
    id:
    builtins.isString id
    && builtins.match "[A-Za-z0-9][A-Za-z0-9._-]*(/[A-Za-z0-9][A-Za-z0-9._-]*)*" id != null;
  edits =
    if project == null then
      { }
    else if
      !(exact [ "id" "manifest" ] project && validId project.id && builtins.isPath project.manifest)
    then
      fail "Supply one exact project id and a local manifest path. Project globs and overlay functions cannot select protected files."
    else if
      !(
        exact [ "files" "project" "version" ] data
        && builtins.isInt data.version
        && data.version == 1
        && builtins.isAttrs data.files
      )
    then
      fail "The project manifest needs version 1, project and a files table. Check the supported format."
    else if data.project != project.id then
      fail "The manifest belongs to a different project. Select a manifest for this exact project id."
    else
      data.files;

  apply =
    target: spec:
    let
      root = subject target;
      exists = builtins.hasAttr target original;
      op =
        if builtins.isAttrs spec && builtins.length (names spec) == 1 then
          builtins.head (names spec)
        else
          "";
      file = spec.${op};
      source = requireSource "Project file for ${target}" "regular" (
        builtins.dirOf manifest + "/${file}"
      );
      parts = original.${target};
    in
    if
      !(builtins.hasAttr root protected)
      || isMarker target
      || !(builtins.all literal (builtins.filter builtins.isString (builtins.split "/" target)))
    then
      fail "Project target ${builtins.toJSON target} must name a literal file inside a tagged skill. Markers cannot be edited."
    else if
      !(builtins.elem op [
        "replace"
        "append"
        "appendix"
        "add"
      ])
      || !(literal file)
    then
      fail "Choose one operation and a literal sibling file name for ${target}. Directories and patterns are unsupported."
    else if exists == (op == "add") then
      fail "Check ${target}. Use add only for a new file and replace, append or appendix only for an existing file."
    else if op == "appendix" && target != "${root}/SKILL.md" then
      fail "An appendix must target ${root}/SKILL.md. Use append for other files."
    else if op == "appendix" then
      addAppendix source parts
    else if op == "append" then
      parts ++ [ source ]
    else
      [ source ];

  selected = builtins.mapAttrs apply edits;
  combined = original // selected;
  collisions = names (builtins.intersectAttrs (directories combined) combined);
in
{
  reserved = path: isMarker path || builtins.hasAttr (lower (subject path)) folded;
  files = builtins.deepSeq protected (
    if edits != { } && collisions != [ ] then
      fail "A project file conflicts with a directory at ${builtins.head collisions}. Choose another path."
    else
      selected
  );
}
