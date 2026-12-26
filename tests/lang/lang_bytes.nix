let
  cafe = "café";
  a = builtins.substring 0 1 "é";
  b = builtins.substring 1 1 "é";
  head4 = builtins.substring 0 4 cafe;
  tail1 = builtins.substring 4 1 cafe;
  joined = head4 + tail1;
  sepJoined = builtins.concatStringsSep "" [ "caf" a b ];
in
{
  byteLen = builtins.stringLength cafe;
  splitLen = builtins.stringLength head4;
  reassembled = joined == cafe;
  sepReassembled = sepJoined == cafe;
  rawSha256 = builtins.hashString "sha256" a;
  replaceUtf8 = builtins.replaceStrings [ "é" ] [ "e" ] cafe;
  replaceRaw = builtins.replaceStrings [ a b ] [ "C" "A" ] (a + b);
  highGtAscii = a > "a";
  highOrder = a < b;
  lessThanOk = builtins.lessThan b a;
  baseOfSplit = builtins.stringLength (builtins.baseNameOf ("dir/" + a));
  dirOfSplit = builtins.dirOf ("dir/" + a);
  indentedRaw = builtins.stringLength ''
    ${a}
  '';
}
