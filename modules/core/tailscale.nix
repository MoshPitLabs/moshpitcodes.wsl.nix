# Tailscale daemon for private tailnet networking and HTTPS reverse-proxying
# (used by T3 Code's `--tailscale-serve` / `T3CODE_TAILSCALE_SERVE=true`).
# Initial tailnet authentication stays interactive
# (`sudo tailscale up --operator="$USER"`), and HTTPS certificates must be
# enabled in the Tailscale admin console (DNS -> HTTPS Certificates).
{ username, ... }:
{
  services.tailscale = {
    enable = true;
    # Allow the default WSL user to manage Tailscale Serve and fetch TLS certs
    # without root (required by the user-level T3 Code service).
    extraSetFlags = [ "--operator=${username}" ];
    permitCertUid = username;
  };
}
