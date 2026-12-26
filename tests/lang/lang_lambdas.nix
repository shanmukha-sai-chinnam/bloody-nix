let
  f1 = { a, b ? a + 1, ... } @ args: a + b + (args.c or 0);
  f2 = args @ { x, y }: x * y + args.x;
  curry = a: b: c: a + b * c;
in {
  r1 = f1 { a = 10; };
  r2 = f1 { a = 10; c = 5; };
  r3 = f2 { x = 3; y = 4; };
  r4 = curry 1 2 3;
  argsMeta = builtins.functionArgs f1;
}
