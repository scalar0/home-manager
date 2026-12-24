{ lib }:
let
  account = name: organizations: {
    inherit organizations;
    alias = "github-${name}";
    name = "op://VCS/${name}/name";
    email = "op://VCS/${name}/email";
    authenticationKey = "op://VCS/${name} SSH/public key";
    signingKey = "op://VCS/${name} Signing/public key";
    token = "op://VCS/${name}/token";
  };
in
import ../vcs.nix {
  inherit lib;
  cfg = {
    enable = true;
    defaultIdentity = "personal";
    identities = {
      personal = account "personal" [ ];
      work = account "work" [ "example-org" ];
    };
  };
}
