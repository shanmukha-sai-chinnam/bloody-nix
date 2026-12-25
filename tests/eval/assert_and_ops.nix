assert 1 + 1 == 2;
let
  x = -5;
in {
  neg = -x;
  str_add = "hello" + " " + "world";
  eq = (1 == 1) && (1 != 2);
  cmp = (2 <= 2) && (3 >= 2) && (1 < 2) && (3 > 2);
}
