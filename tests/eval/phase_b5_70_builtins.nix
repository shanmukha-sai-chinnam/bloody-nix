{
  sv1 = builtins.splitVersion "1.2.3pre1-rc2";
  sv2 = builtins.splitVersion "";
  sv3 = builtins.splitVersion "2.3a";
  sv4 = builtins.splitVersion "01..2";
  div1 = builtins.div 7 2;
  div2 = builtins.div (-7) 2;
  ba = builtins.bitAnd 12 10;
  bo = builtins.bitOr 12 10;
  bx = builtins.bitXor 12 10;
  zip = builtins.zipAttrsWith (n: vs: { inherit n vs; }) [ { a = 1; b = 2; } { a = 3; c = 4; } ];
  seq = builtins.seq 1 2;
  dseq = builtins.deepSeq { a = [ 1 2 ]; } 3;
  aec = builtins.addErrorContext "ctx" 42;
  hc = builtins.hasContext "hi";
  udc = builtins.unsafeDiscardStringContext "hi";
}
