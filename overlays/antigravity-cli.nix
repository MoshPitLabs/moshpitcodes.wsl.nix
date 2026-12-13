# T3 Code needs agy >= 1.5.22 for usage limits. Use Google's CLI release
# on WSL until nixpkgs catches up. The ACP runtime is a separate package.
_final: prev:
let
  version = "1.5.31";
in
prev.lib.optionalAttrs (prev.stdenv.hostPlatform.system == "x86_64-linux") {
  antigravity-cli =
    if prev.lib.versionOlder prev.antigravity-cli.version version then
      prev.antigravity-cli.overrideAttrs {
        inherit version;
        src = prev.fetchurl {
          url = "https://storage.googleapis.com/antigravity-public/antigravity-cli/${version}-6137101020954624/linux-x64/cli_linux_x64.tar.gz";
          hash = "sha512-A5G0EwIpuhrAOS+eLI5pnp+JG836I+j5a3pqmWnLGEGYG+PkKJV2OeHFPMRoEIkfHbgpol7PLk1Qn0qPSLEljg==";
        };
      }
    else
      prev.antigravity-cli;
}
