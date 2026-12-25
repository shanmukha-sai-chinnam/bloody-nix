let
  greeting = "hello";
  who = "blood";
  src = { a = 1; b = 2; };
  ns = { x = 10; greeting = "shadowed"; };
in {
  interp = "${greeting}, ${who}!";
  nested_interp = "outer(${"inner-" + who})";
  escaped = "\${not_interp}";
  indented = ''
    line1
      ${who}
  '';
  indented_esc = ''a''$b'''c'';
  with_lex = with ns; "${greeting}-${who}";
  with_val = with ns; x + 5;
  with_nested = with { a = 1; b = 2; }; with { b = 20; }; a + b;
  inh_plain = { inherit greeting who; };
  inh_from = { inherit (src) a b; };
  inh_rec = rec { inherit (src) a; sum = a + 9; };
}
