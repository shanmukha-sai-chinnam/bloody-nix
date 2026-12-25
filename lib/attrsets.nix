# Pure Nix attrset helper functions (minimal nixpkgs/lib-style subset).
# Validated with `nix eval`; ready for `bloody-nix-eval` once lambdas land.
rec {
  hasAttrByPath = path: set:
    if path == [ ] then true
    else
      let
        name = builtins.head path;
        rest = builtins.tail path;
      in
      builtins.isAttrs set && builtins.hasAttr name set && hasAttrByPath rest set.${name};

  attrByPath = path: default: set:
    if path == [ ] then set
    else
      let
        name = builtins.head path;
        rest = builtins.tail path;
      in
      if builtins.isAttrs set && builtins.hasAttr name set then
        attrByPath rest default set.${name}
      else
        default;

  nameValuePair = name: value: { inherit name value; };

  filterAttrs = pred: set:
    builtins.listToAttrs (
      builtins.concatMap (
        name:
        let v = set.${name}; in
        if pred name v then [ (nameValuePair name v) ] else [ ]
      ) (builtins.attrNames set)
    );

  optionalAttrs = cond: as: if cond then as else { };
}
