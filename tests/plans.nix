{ lib, pkgs }:
let
  src = ../examples/plugin;
  target = "skills/write-guide/SKILL.md";
  other = "skills/review-guide/SKILL.md";
  base = src + "/${target}";
  voice = ../examples/editorial/voice.md;
  stack = ../examples/site/stack.md;
  resolve = overlays: lib.plan { inherit src overlays; };

  # Enumerate short histories, shortest first. The oracle reads backwards
  # to the last swap, independently of how the library applies layers.
  ops = {
    swap = lib.replace target voice;
    tail = lib.append target stack;
    note = lib.appendix "write-guide" voice;
  };
  histories =
    n:
    if n == 0 then
      [ [ ] ]
    else
      builtins.concatMap (xs: map (op: xs ++ [ op ]) (builtins.attrNames ops)) (histories (n - 1));
  cases = builtins.concatMap histories [
    0
    1
    2
    3
    4
  ];
  read = builtins.readFile;
  expected =
    reversed:
    if reversed == [ ] then
      read base
    else if builtins.head reversed == "swap" then
      read voice
    else
      expected (builtins.tail reversed)
      + (if builtins.head reversed == "note" then "\n\n" + read voice else read stack);
  history =
    trace:
    let
      files = resolve (map (op: ops.${op}) trace);
      actual = builtins.concatStringsSep "" (map read files.${target});
    in
    if actual == expected (pkgs.lib.reverseList trace) then
      true
    else
      throw "Unexpected file contents after ${builtins.toJSON trace}. Check replacement and append order.";

  # prev captures the version at this layer. final sees a later replacement.
  copy = resolve [
    (final: prev: {
      ${other} = final.${target};
      "plugin.json" = prev.${target};
    })
    (lib.replace target stack)
  ];
  invalid = {
    unknown = [ (lib.append "wrong.md" voice) ];
    traversal = [ (lib.replace "../plugin.json" voice) ];
    absolute = [ (lib.replace "/plugin.json" voice) ];
    missingName = [ (lib.replace null voice) ];
    missingSkill = [ (lib.appendix "absent" voice) ];
    nestedSkill = [ (lib.appendix "../write-guide" voice) ];
    unknownTreeEntry = [ (lib.replaceTree ./files) ];
    missingAnchor = [ (lib.extendTree "skills/typo" ./expanded) ];
    escapeAnchor = [ (lib.extendTree "skills/../skills" ./expanded) ];
    fileAnchor = [ (lib.extendTree target ./expanded) ];
    linkedTree = [ (lib.extendTree "skills" ./linked) ];
    directoryOverFile = [ (lib.extendTree "skills/write-guide" ./conflicts/directory) ];
    fileOverDirectory = [ (lib.extendTree "skills/write-guide" ./conflicts/file) ];
    addedTooLate = [
      (lib.append "skills/review-guide/references/print.md" voice)
      (lib.extendTree "skills/review-guide" ./expanded)
    ];
    missingSource = [ (lib.replace target ./absent) ];
    directory = [ (lib.append target src) ];
    linkedFile = [ (lib.append target ./linked/link) ];
    hiddenInvalidEdit = [
      (lib.replace target src)
      (lib.replace target voice)
    ];
    malformedLayer = [ true ];
    malformedEdits = [ (_final: _prev: [ ]) ];
    emptyFileList = [ (_final: _prev: { ${target} = [ ]; }) ];
    injectedPath = [ (_final: _prev: { ${target} = [ "relative" ]; }) ];
  };
  reject =
    name: expr:
    if (builtins.tryEval (builtins.deepSeq expr true)).success then
      throw "Invalid case ${name} produced a plugin plan. Reject it before building."
    else
      true;
  rejections = builtins.mapAttrs (name: layers: reject name (resolve layers)) invalid;
in
builtins.deepSeq
  [
    (map history cases)
    rejections
    (reject "linked base" (lib.plan { src = ./linked; }))
    (reject "file as root" (lib.plan { src = stack; }))
    (reject "unordered layers" (resolve { }))
    (reject "invalid build"
      (lib.build {
        inherit pkgs src;
        overlays = invalid.traversal;
      }).drvPath
    )
  ]
  (
    if copy.${other} == [ stack ] && copy."plugin.json" == [ base ] then
      pkgs.writeText "overlay-plans" "Checked ${toString (builtins.length cases)} ordered histories, final and prev, and invalid inputs.\n"
    else
      throw "A dependency resolved at the wrong layer. Check the final and prev bindings."
  )
