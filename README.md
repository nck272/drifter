# drifter

Minimal wallpaper utility for Wayland. PNG only.

- Use `drifter` alone for a static wallpaper across workspaces.
- Use `drifter` with `drifter-client` to change wallpaper when the active workspace changes.

Both are built as binaries in `zig-out/bin/`.

## Architecture

- `drifter` runs a simple loop: draw the current wallpaper, then wait for a request on `/tmp/drifter.sock`.
- `drifter cli [next|prev|goto|create|update] ...` sends a text command to that socket.
- `drifter-client` watches Wayland workspace events and sends `cli create`/`cli goto` so the wallpaper follows the active workspace.
- `drifter` must be running before `drifter-client`.

## Build

Requires Zig (0.17.1), `wayland-client`, Wayland protocols, and Cairo.

```sh
zig build 
```

NixOS (using the included shell):

```sh
nix-shell --run "zig build"
```

## Usage

Start the wallpaper daemon (path must be absolute):

```sh
./zig-out/bin/drifter exec /absolute/path/to/pngs --fill --forward
```

or 

```sh
./zig-out/bin/drifter exec --dir /absolute/path/to/dir --fill --forward
```

- Mode: `--center` `--fit` `--fill` `--tile` `--stretch`
- Sort: `--forward` `--reverse` `--shuffle`

Optional: switch wallpaper on workspace changes (run after `drifter`):

```sh
./zig-out/bin/drifter-client
```

## Commands

Send requests to a running `drifter` instance:

```sh
drifter cli next
drifter cli prev
drifter cli goto [index]
drifter cli create [index]
drifter cli update --path /absolute/path/to/pngs
drifter cli update --mode --fill
```

Or send directly to the socket:

```sh
echo "cli next" | nc -U -N /tmp/drifter.sock
```
