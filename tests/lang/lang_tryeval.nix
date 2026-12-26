{
  ok = builtins.tryEval (2 + 3);
  failThrow = builtins.tryEval (throw "boom");
  failAssert = builtins.tryEval (assert false; 1);
  lazyOk = (builtins.tryEval { bad = throw "inner"; }).success;
}
