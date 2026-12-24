# Public references only. Replace the examples before enabling this profile.
{
  enable = false;
  defaultIdentity = "personal";
  identities = {
    personal = {
      alias = "github-personal";
      organizations = [ ];
      name = "op://VCS/Personal Git/name";
      email = "op://VCS/Personal Git/email";
      authenticationKey = "op://VCS/Personal SSH/public key";
      signingKey = "op://VCS/Personal Signing/public key";
      token = "op://VCS/Personal Git/token";
    };
    work = {
      alias = "github-work";
      organizations = [ "example-org" ];
      name = "op://VCS/Work Git/name";
      email = "op://VCS/Work Git/email";
      authenticationKey = "op://VCS/Work SSH/public key";
      signingKey = "op://VCS/Work Signing/public key";
      token = "op://VCS/Work Git/token";
    };
  };
}
