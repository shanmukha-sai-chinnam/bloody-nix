let
  a = { x = 1; nested = { y = "hi"; }; };
  b = { x = 2; z = true; };
  merged = a // b;
in {
  val = merged.x;
  has_y = merged ? nested.y;
  has_missing = merged ? nope.deep;
  fallback = merged.missing or 99;
  short_if = if true then 7 else 1 / 0;
  short_or = true || (1 / 0 == 0);
  short_and = false && (1 / 0 == 0);
  impl_t = false -> (1 / 0 == 0);
}
