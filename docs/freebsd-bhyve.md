# FreeBSD and bhyve port

## Goal

Keep the Apple container project as the source for the CLI, OCI image handling,
build services, networking above the host boundary, persistence, and cluster
modules. FreeBSD/bhyve should add or replace only the host virtualization
kernel and the host-facing integration required to run it.

The initial target is `amd64`.

## Repository model

Use an Apple upstream remote and a dedicated FreeBSD branch:

```sh
git remote add apple https://github.com/apple/container.git
git switch -c freebsd/bhyve
```

Do not fork or copy the whole Apple repository. Pull upstream changes into
`freebsd/bhyve` with:

```sh
scripts/sync-apple.sh
```

Use `scripts/sync-apple.sh --check` in CI. It exits with status `3` when Apple
upstream has commits that are not yet merged.

To synchronize an Apple release or tag instead of the moving `main` branch:

```sh
APPLE_REF=v0.7.0 scripts/sync-apple.sh
# or
make sync-apple-release APPLE_REF=v0.7.0
```

The sync script refuses to merge a dirty worktree. It adds the Apple remote
only if it is missing and merges upstream commits with the normal Git history.
Do not use `--squash`, overwrite `Package.resolved`, or modify Apple modules
outside the low-level integration boundary.

Keep local FreeBSD changes isolated in the following areas:

- `Sources/ContainerOS/Hypervisor/FreeBSD/` - bhyve process and VM lifecycle
- `Sources/ContainerOS/Hypervisor/Darwin/` - existing Virtualization.framework adapter
- `Sources/ContainerOS/Hypervisor/Protocol.swift` - host-neutral VM contract
- `scripts/freebsd/` - FreeBSD provisioning and service helpers
- `docs/freebsd-bhyve.md` - platform behavior and limitations

Apple-owned files and packages must remain unchanged unless a behavior change
is intentionally shared upstream. Resolve merge conflicts in this order:

1. Preserve Apple behavior for all modules above the hypervisor boundary.
2. Restore the bhyve implementation around the changed host-neutral interface.
3. Add or update a focused regression test for the conflict.
4. Update this document when host capabilities or assumptions change.

## Host hypervisor boundary

The boundary must hide the following operations from the container runtime:

- VM start, stop, reset, and status
- CPU and memory configuration
- Kernel and initial filesystem attachment
- Block and character device attachment
- Host network interface attachment
- VM console and diagnostic logs

The host-neutral runtime must not import `Virtualization`, `VZ*`, or bhyve
specific types.

## Darwin implementation

The Darwin adapter owns all existing `Virtualization.framework` integration,
including `VZVirtualMachineManager`, nested virtualization checks, vmnet, and
Rosetta options.

Apple updates can replace the adapter internals while preserving the host
hypervisor interface.

## FreeBSD implementation

The FreeBSD adapter owns bhyve integration. It starts a bhyve guest and
reconstructs lifecycle state from the host process and bhyvectl. A launch
implementation must use only stable host interfaces and must not require Swift
bindings to libbhyve.

The initial C bridge is implemented as the `CBhyve` SwiftPM target. It exposes
only these lifecycle operations:

- `cbhyve_vm_start`
- `cbhyve_vm_stop`
- `cbhyve_vm_status`
- `cbhyve_vm_destroy`

`BhyveHypervisor` in `ContainerOS` is the Swift wrapper around that C API.
FreeBSD builds call `/usr/sbin/bhyve`; non-FreeBSD builds compile the same
interface but return an unsupported-host error.

## Native FreeBSD build

Run the native build from FreeBSD:

```sh
pkg install gmake
gmake freebsd-build
sudo gmake freebsd-install
container-freebsd status test-vm
```

Requirements:

- FreeBSD `amd64`
- Swift toolchain
- `/dev/vmm`
- `/usr/sbin/bhyve`
- Loaded `vmm` kernel module
- Permissions to create and manage bhyve domains

Before a production implementation is accepted:

- Verify `/dev/vmm` and the required bhyve kernel modules.
- Define fixed bhyve process and log paths.
- Provide deterministic guest shutdown and timeout behavior.
- Define networking for each supported FreeBSD network backend.
- Record a kernel build and guest init contract.
- Add a bhyve integration test that starts, probes, and stops a guest.

## Dependency rule

The Apple `Containerization` package remains a dependency. If FreeBSD requires
a change in that package, create a separate `containerization-freebsd` patch
branch or fork, keep it pinned, and expose only the host-neutral surface.
The main repository must be able to move to newer Apple modules without
copying those modules into this repository.
