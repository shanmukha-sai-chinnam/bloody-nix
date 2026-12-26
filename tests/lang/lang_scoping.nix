let
  x = 1;
  env = { x = 99; y = 20; z = 30; };
  outer = with env; {
    lexWins = x;
    fromWith = y;
    shadowed = let y = 2; in y;
    inheritPlain = { inherit x; };
    inheritFrom = { inherit (env) z; };
  };
in outer
