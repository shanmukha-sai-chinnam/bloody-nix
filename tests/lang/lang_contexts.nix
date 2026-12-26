let
  src = builtins.toFile "ctx-test.txt" "bloody";
  d = derivation {
    name = "ctx-drv";
    system = "x86_64-linux";
    builder = "/bin/sh";
    src = src;
  };
in {
  plain = builtins.hasContext "plain";
  fileCtx = builtins.hasContext src;
  discarded = builtins.hasContext (builtins.unsafeDiscardStringContext src);
  concatCtx = builtins.hasContext ("pre-" + src);
  drvOutCtx = builtins.hasContext d.outPath;
  drvPathCtx = builtins.hasContext d.drvPath;
}
