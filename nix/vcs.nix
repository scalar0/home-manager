{
  lib,
  cfg ? import ./identities.nix,
}:
let
  inherit (cfg) identities defaultIdentity;
  ids = builtins.attrNames identities;
  accounts = builtins.attrValues identities;
  validName = s: builtins.match "[a-z0-9][a-z0-9-]*" s != null;
  field = suffix: ref: builtins.match "op://VCS/[A-Za-z0-9_. -]+/${suffix}" ref != null;
  validAccount =
    a:
    validName a.alias
    && lib.all validName a.organizations
    && field "name" a.name
    && field "email" a.email
    && field "public key" a.authenticationKey
    && field "public key" a.signingKey
    && field "token" a.token;
  path = id: "~/.config/git/hm-${id}.gitconfig";
  sshPrefixes = owner: [
    "git@github.com:${owner}/"
    "ssh://git@github.com/${owner}/"
  ];
  conditions =
    id:
    let
      a = identities.${id};
    in
    map
      (url: {
        condition = "hasconfig:remote.*.url:${url}**";
        path = path id;
      })
      (
        [
          "git@${a.alias}:*/"
          "ssh://git@${a.alias}/"
        ]
        ++ lib.concatMap (owner: sshPrefixes owner ++ [ "https://github.com/${owner}/" ]) a.organizations
      );
in
assert lib.assertMsg
  (
    builtins.hasAttr defaultIdentity identities
    && lib.all validName ids
    && lib.all validAccount accounts
  )
  "Check the default identity, aliases, organizations and VCS field references in nix/identities.nix.";
assert lib.assertMsg (
  lib.allUnique (map (a: a.alias) accounts)
  && lib.allUnique (lib.concatMap (a: a.organizations) accounts)
) "GitHub aliases and organizations must be unique.";
{
  inherit (cfg) enable defaultIdentity;
  tokens = lib.mapAttrs (_: a: a.token) identities;
  git = {
    includes = [
      { path = path defaultIdentity; }
    ]
    ++ lib.concatMap conditions (lib.remove defaultIdentity ids);
    settings = {
      user.useConfigOnly = true;
      url = builtins.listToAttrs (
        lib.concatMap (
          a:
          map (
            owner: lib.nameValuePair "git@${a.alias}:${owner}/" { insteadOf = sshPrefixes owner; }
          ) a.organizations
        ) accounts
      );
    };
  };
  public = {
    identities = lib.mapAttrs (_: a: {
      inherit (a)
        name
        email
        authenticationKey
        signingKey
        ;
    }) identities;
    ssh =
      lib.concatMapStrings (id: ''
        Host ${identities.${id}.alias}${lib.optionalString (id == defaultIdentity) " github.com"}
          HostName github.com
          User git
          IdentitiesOnly yes
          IdentityFile ~/.ssh/hm-${id}.pub
      '') ids
      + "Host *\n";
  };
}
