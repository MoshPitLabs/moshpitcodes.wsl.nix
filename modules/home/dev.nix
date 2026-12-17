{ lib, pkgs, ... }:
{
  home.packages = with pkgs; [
    ansible
    bun
    cilium-cli
    devenv
    docker-compose
    gcc
    gh
    go
    go-migrate
    gradle_9
    jdk25
    just
    k9s
    kubectl
    kubectx
    kubernetes-helm
    maven
    nix-output-monitor
    nix-prefetch-github
    nodejs
    # npm 12 wins over the npm 11 bundled in pkgs.nodejs (see overlays/npm.nix).
    (lib.hiPrio npm12)
    nvd
    pnpm
    postgresql
    protobuf
    protoc-gen-go
    protoc-gen-go-grpc
    python3
    rancher
    rustup
    sqlc
    talosctl
    terraform
    terraform-docs
    terraform-ls
    tflint
    tfsec
    typescript
    uv
    wrangler
    zellij
    zig
  ];
}
