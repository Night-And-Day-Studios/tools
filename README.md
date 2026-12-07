# Tools

This repository is a monorepo for Rust tools and Roblox libraries:

- `rust/featureTree` is the `feature-tree` Rust program, distributed through
  Rokit.
- `roblox/networking` is the `be0olej/networking` Wally library.

## Install tools

Rokit installs the pinned tools in the root `rokit.toml`, including the
`feature-tree` release binary. From the repository root, install them with:

```sh
rokit install
```

The `feature-tree` release is built from `rust/featureTree` by the
`release-feature-tree` GitHub Actions workflow. Create a `v0.1.0` tag to publish
the version currently pinned here. Rokit downloads a released binary; it does
not build the Rust source.

Rojo and the Wally CLI are also pinned tools. Wally itself installs Roblox
libraries, as described below.

## Build the local Rojo project

The root `default.project.json` maps the Networking source to
`ReplicatedStorage.Packages.Networking`:

```sh
rojo build -o tools.rbxlx
```

## Work with Roblox libraries

Wally manifests belong to individual libraries. Install Networking's
dependencies from the repository root with:

```sh
wally install --project-path roblox/networking
```

To package it for inspection, or when preparing a release:

```sh
wally package --project-path roblox/networking --list --output networking.zip
```

To publish, first make sure the package is registered with its configured Wally
registry, then authenticate and publish from its directory:

```sh
cd roblox/networking
wally login
wally publish
```

Consumers can then add the published version to their own `wally.toml`:

```toml
[dependencies]
Networking = "be0olej/networking@0.1.0"
```

Pushing this monorepo alone does not publish or register a Wally package; the
requested version must be available from the configured registry before a
consumer can install it.
