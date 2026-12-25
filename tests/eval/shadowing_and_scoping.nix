let
  x = 10;
  shadowed = let x = 20; in x;
  non_rec = { x = x; y = x + 1; };
  inner_rec = rec { a = x; b = a + 5; };
in {
  outer = x;
  shadowed = shadowed;
  non_rec = non_rec;
  inner_rec = inner_rec;
}
