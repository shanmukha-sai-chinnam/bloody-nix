let
  inc = x: x + 1;
  mul = x: y: x * y;
  add3 = { a, b ? a + 1, ... } @ args: a + b + (args.extra or 0);
  sum = n: if n == 0 then 0 else n + sum (n - 1);
  makeAdder = base: n: base + n;
  add10 = makeAdder 10;
  f_xml = { b ? 1, a, ... }: a + b;
in {
  inc4 = inc 4;
  curried = mul 3 7;
  default_used = add3 { a = 5; };
  default_overridden = add3 { a = 5; b = 10; extra = 2; };
  rec_sum = sum 10;
  closure = add10 25;
  inline_app = (x: x * x) 6;
  at_front = (args @ { x, y }: x + y + args.x) { x = 3; y = 4; };
  ellip_ok = f_xml { a = 2; unused = 99; };
}
