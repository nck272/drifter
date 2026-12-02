{ pkgs ? import <nixpkgs> { } }:

# Native dependencies needed by zig-wayland's Scanner, wayland-client, and
# cairo. Zig itself is provided by mise in this project.
pkgs.mkShell {
  nativeBuildInputs = with pkgs; [
    pkg-config
    wayland-scanner
  ];

  buildInputs = with pkgs; [
    wayland
    wayland-protocols
    cairo
  ];
}

