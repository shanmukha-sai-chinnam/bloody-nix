let
  name = "blood";
in {
  esc = "\${name}";
  interp = "hi ${name}!";
  ind = ''
    alpha
      beta
  '';
  indEsc = ''a''$b'''c'';
  len = builtins.stringLength "abcdef";
  sub = builtins.substring 2 3 "abcdef";
}
