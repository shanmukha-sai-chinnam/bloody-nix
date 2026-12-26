let
  fact = n: if n <= 1 then 1 else n * fact (n - 1);
  even = n: if n == 0 then true else odd (n - 1);
  odd = n: if n == 0 then false else even (n - 1);
  r = rec {
    a = b + 1;
    b = 41;
  };
in {
  fact5 = fact 5;
  even6 = even 6;
  odd5 = odd 5;
  recA = r.a;
}
