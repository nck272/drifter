# drifter

A minimal Wayland wallpaper setter, forked from [swaybg](https://github.com/swaywm/swaybg) and rewritten in Zig. Only PNG images are supported.

## Requirements

- zig 0.17.1
- cairo
- wayland-client and wayland-protocols

## Build

Run command:

```sh
zig build --release=fast
```

or using nix:

```shell
nix-shell --run 'zig build --release=fast'
```

## Run

Run command:

```sh
./zig-out/bin/drifter <path-to-img> --mode <mode> [stretch|fill|fit|center|tile]
```

## References

- swaybg: https://github.com/swaywm/swaybg
- zig-wayland: https://codeberg.org/ifreund/zig-wayland
