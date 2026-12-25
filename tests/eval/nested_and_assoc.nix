let
  s = { a = { b = 1; }; num = 5; };
in {
  deep_ok = s ? a.b;
  deep_miss = s ? a.c.d;
  through_int = s ? num.sub;
  default_ok = s.a.b or 99;
  default_miss = s.a.missing or 99;
  default_deep = s.missing.deep or 77;
  nested_if = if false then 1 else if true then 2 else 1 / 0;
  empty_list = [];
  empty_set = {};
  sub_assoc = 10 - 3 - 2;
  div_assoc = 24 / 6 / 2;
}
