let
  boom = throw "should never force";
  attrs = { ok = 42; bad = boom; };
  lst = [ 7 boom 9 ];
in {
  attr = attrs.ok;
  head = builtins.head lst;
  shortAnd = false && boom;
  shortOr = true || boom;
  shortImpl = false -> boom;
  shortIf = if true then 1 else boom;
}
