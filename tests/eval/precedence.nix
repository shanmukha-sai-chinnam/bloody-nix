{
  imp_or = false || true -> false;
  or_and = true || false && false;
  and_eq = 1 == 1 && 2 != 3;
  add_mul = 2 + 3 * 4 - 6 / 2;
  neg_mul = -(2 * 3) + 10;
  upd_prec = ({ a = 1; b = 2; } // { b = 3; c = 4; }).b;
  concat_assoc = [ 1 ] ++ [ 2 ] ++ [ 3 ];
  cmp_chain = (1 < 2) && (2 <= 2) && (3 > 2) && (2 >= 2);
}
