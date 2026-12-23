# Run separately from flake evaluation so checks need no builds at eval time.
let
  flake = builtins.getFlake (toString ../.);
  outputs = flake.checks.${builtins.currentSystem};
  read = builtins.readFile;
  hash = builtins.hashFile "sha256";
  require = condition: message: if condition then true else throw message;
  collect =
    root: prefix:
    let
      entries = builtins.readDir "${root}/${prefix}";
    in
    builtins.concatMap (
      name:
      let
        key = prefix + name;
      in
      if entries.${name} == "directory" then
        collect root (key + "/")
      else if entries.${name} == "regular" then
        [ key ]
      else
        throw "Expected a real file at ${key}, found ${entries.${name}}."
    ) (builtins.attrNames entries);

  writer = "skills/write-guide/SKILL.md";
  review = "skills/review-guide/SKILL.md";
  style = "skills/write-guide/references/style.md";
  original = ../examples/plugin;
  withVoice = read (original + "/${writer}") + "\n\n" + read ../examples/editorial/voice.md;
  withStack = withVoice + "\n\n" + read ../examples/site/stack.md;
  sameTree =
    label: expected:
    let
      root = outputs.${label};
      keys = collect original "";
    in
    [
      (require (
        collect root "" == keys
      ) "${label} changed the file set. Compare the output with the base directory.")
      (map (
        key:
        require (
          read "${root}/${key}" == (expected.${key} or (read (original + "/${key}")))
        ) "${label} produced unexpected bytes in ${key}. Check file and appendix order."
      ) keys)
    ];
  mixed = outputs.mixed;
  expanded = outputs.expanded;
  protected = "skills/publish-guide";
  handbook = outputs.handbook;
in
builtins.deepSeq
  [
    (sameTree "base" { })
    (require (
      read "${handbook}/${protected}/SKILL.md"
      == read (original + "/${protected}/SKILL.md") + "\n\n" + read ../examples/handbook/print.md
      &&
        read "${handbook}/${protected}/.no-silver-bullet"
        == read (original + "/${protected}/.no-silver-bullet")
      && read "${handbook}/${protected}/references/checklist.md" == read ../examples/handbook/checklist.md
      && read "${handbook}/${review}" == read ../examples/site/files/skills/review-guide/SKILL.md
      && builtins.length (collect handbook "") == builtins.length (collect original "") + 1
    ) "The handbook must get its own appendix and checklist alongside the shared review edit.")
    (require (
      read "${expanded}/${review}" == read ./expanded/SKILL.md
      &&
        read "${expanded}/skills/review-guide/references/print.md"
        == read ./expanded/references/print.md + "right"
      && read "${expanded}/${writer}" == read (original + "/${writer}")
      && builtins.length (collect expanded "") == builtins.length (collect original "") + 1
    ) "An extension must replace the selected skill, include its resources and preserve siblings.")
    (sameTree "editorial" {
      ${writer} = withVoice;
      ${style} = read ../examples/editorial/style.md;
    })
    (sameTree "site" {
      ${writer} = withStack;
      ${style} = read ../examples/editorial/style.md + read ../examples/site/terminology.md;
      ${review} = read (../examples/site/files + "/${review}");
    })
    (require (
      collect mixed "" == collect ./files ""
    ) "The byte tests changed the set of regular files.")
    (require (
      read "${mixed}/.plugin/metadata" == "rightright"
    ) "Append after replace must start with the replacement.")
    (require (
      hash "${mixed}/notes" == hash (./files + "/with space.bin")
    ) "Replace after append must discard the earlier contents.")
    (require (
      read "${mixed}/empty" == "right"
    ) "Appending to an empty file must write only the supplied bytes.")
    # SHA-256 of the bytes 'left', NUL, 'right'. Nix strings cannot represent NUL.
    (require (
      hash "${mixed}/with space.bin" == "a8bf3285e2c06883247ccc859fa41ad965f343ae6579b6b6b127c5d8280c9701"
    ) "Binary append changed a byte or added a separator. Check byte concatenation.")
  ]
  "Verified independent plugins, project-only files, new resources, both edit orders and binary data.\n"
