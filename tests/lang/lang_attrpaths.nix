let
  s = {
    a.b = 1;
    a.c = 2;
    "d-e" = 3;
  };
in {
  ab = s.a.b;
  ac = s.a.c;
  de = s."d-e";
  hasAb = s ? a.b;
  hasAx = s ? a.x;
  orHit = s.a.b or 99;
  orMiss = s.a.x or 99;
}
