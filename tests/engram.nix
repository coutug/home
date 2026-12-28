args:
let
  release = import ../home/programs/engram.nix;
  rejected = overrides: !(builtins.tryEval (release (args // overrides))).success;
in
assert rejected { pluginUrl = "https://raw.githubusercontent.com/Gentleman-Programming/engram/v0.0.0/plugin/opencode/engram.ts"; };
assert rejected { plugin = builtins.toFile "truncated.ts" ''const bin = override ?? "engram";''; };
(release args).package
