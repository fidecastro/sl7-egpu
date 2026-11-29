# A Tesla P4 with NVIDIA's driver, for compute

`sl7-egpu attach --driver nvidia` binds one held NVIDIA card behind a dock to
NVIDIA's proprietary driver, for CUDA and NVML with no display. `sl7-egpu
detach` puts it back. Nothing in the kernel driver is specific to NVIDIA or to
any dock: this is userspace, and it only uses the `trust`, `distrust` and
`trusted` attributes and the two host parameters.

There is no IOMMU for tunnelled PCIe on this laptop at EL1. A trusted card can
read and write all memory. Plugging a dock in, and recognising which dock it
is, never grants trust; only an explicit `attach` does.

## What has been run

| | |
|---|---|
| Laptop, port | Surface Laptop 7 15", hinge side |
| Enclosure | AOOSTAR AG03 |
| Card | Tesla P4 (`10de:1bb3`), cooled |
| Driver | NVIDIA 580.196.11 for Linux aarch64, unmodified, built against the running kernel |
| Result on the bench | 6,127 checked CUDA launches in one open session over 90 s, every result verified on the CPU |

That result came from the bench runner, with the same kernel attributes this
tool uses. **This tool's NVIDIA path has only been run against fixtures**
(`tests/sl7-egpu-fixtures`), not yet on the card. Any other card is refused
unless `--unverified` is given.

## Before

- NVIDIA's `nvidia.ko` and `nvidia-uvm.ko`, built for the running kernel.
  They are proprietary and are not part of this repository. Either install
  them so `modprobe nvidia` finds them, or name their directory with
  `--module-dir`.
- NVIDIA's userspace libraries of the same release, for the programs that will
  use the card.
- The dock plugged in on the hinge side, enclosure powered, work saved.

## Attach

    sudo scripts/sl7-egpu attach --driver nvidia --module-dir /path/to/modules

In order, and undone in reverse if any step fails:

1. Authorises the dock for PCIe with the admission parameter set only for that
   moment. Every function behind it starts held.
2. Picks the held NVIDIA function (or the one named) and checks it is a card
   this path has been run with.
3. Makes sure `nvidia` and nothing else can claim the card. How depends on
   the kernel, and the tool says which it is doing:
   - **A kernel whose `trust` takes a driver name** (the `trust_forms`
     attribute lists `function driver`): the tool writes `<function> nvidia`
     and the kernel binds that driver or none. Other drivers are not touched,
     loaded or not, in use or not.
   - **Any other kernel, including build 26:** trust binds the first matching
     driver that registered, so the tool unloads any other loaded module that
     would claim the card, Nouveau in practice, and reloads it at detach. **If
     that module drives another device, the attach is refused** and nothing is
     changed. A driver that registers between the last check and the bind
     could still win; the tool checks afterwards and withdraws trust, which is
     after that driver's probe has run.
4. Loads `nvidia` with `NVreg_ModifyDeviceFiles=0 NVreg_EnableMSI=1` and any
   `--option`, and requires the driver to report that MSI setting
   (`/proc/driver/nvidia/params`); unreadable counts as wrong. A module
   that is already loaded is used only if it reports the MSI setting this
   attach needs; `--option` and `--module-dir` are refused with it, since they
   could not take effect.
5. Sets the card's runtime power control to `on`, sets `trusted_msi` to what
   this attach asks for (`Y`, or `N` with `--no-msi`, whatever the host had),
   writes the function to `trust`, and puts `trusted_msi` back. Checks that
   `nvidia`, and nothing else, bound.
6. Makes `/dev/nvidiactl`, and `/dev/nvidia0` when this attach started the
   driver and the card is its only device, loads `nvidia-uvm` and makes its two
   nodes. They are root-only unless `--group` names a group that may use the
   card.

Without a driver name at trust, a list of candidate drivers that cannot be
read, or a udev that does not settle, stops the attach before any trust: the
tool cannot tell what would bind.

The admission switch is recorded before it is changed, apart from any
function. If it cannot be put back, no further attach is accepted and `detach`
retries it, with or without a dock.

Trust is withdrawn first when a later step fails, and the hold is then checked.
Anything the undo could not finish is listed, and stays recorded in
`/run/sl7-egpu/` so that `sudo sl7-egpu detach` retries it. A dock this attach
authorised is deauthorised again only if every function behind it is verified
held; otherwise it stays, so the functions remain visible.

The card is not opened. NVIDIA allocates its interrupt vector when the first
program opens the card and releases it at the last close, so an attached, idle
card shows no vector in `status`. `status` reads sysfs only.

Options: `--no-msi` (legacy interrupt; the last close then hung on the bench
until the root's error reporting was quietened), `--no-uvm` (NVML only),
`--group GROUP`, `--option KEY=VALUE` (repeatable, passed to the module),
`--unverified`.

## Detach

    sudo scripts/sl7-egpu detach

It refuses while a program has `/dev/nvidia*` or `/dev/nvidia-uvm*` open, or
while the modules' use counts say something has that the tool cannot see. A
compute client has no DRM node, so this is the check that matters here. Once
the client has exited, a plain detach works; `--force` is not needed and does
not override a module that refuses to unload.

It then unloads `nvidia-uvm`, withdraws trust, and verifies the function is
held (no driver, bus mastering off, held override in place), restores the
runtime power control, unloads `nvidia`, removes the nodes it made, reloads
what it unloaded, and deauthorises the dock unless `--keep-tunnel` is given or
another function is still trusted.

The report keeps three things apart: the hold, the dock's authorisation, and
the health of the link. A clean detach says nothing about the link.

"Verified held" means no driver, the hold override in place, and a PCI command
register that was read and has bus mastering clear. A register that cannot be
read is reported as unknown, never as held.

If the card is held but the host-side work fails (a module that will not
unload, a power setting or a module that cannot be put back), detach says so,
exits with an error, keeps the record, and leaves the dock authorised. Run it
again once the cause is fixed; it also works after the dock is gone. When
another NVIDIA card uses the same modules, they and the shared nodes are left
in place.

## What to expect from the link

Measured on the bench with this enclosure; none of it is caused or cured by
this tool or by the kernel driver.

- The card-facing link drops from 8 GT/s to 2.5 GT/s for a moment about 0.4 s
  into the first open of the card, with corrected replay errors, and returns
  to 8 GT/s when the open completes. It was at 8 GT/s for the whole of the
  90-second compute run.
- It drops again at the last close, and corrected errors keep being counted
  after the close has returned, for as long as the link stays at 2.5 GT/s.
- A link that stays low is recovered by power-cycling the enclosure. `status`
  and `detach` print the speed and the corrected-error count of the card and
  of the slot.

## Bench settings, for reproduction only

The bench loaded the driver with
`--option NVreg_EnablePCIeGen3=1 --option NVreg_RegistryDwords=RMPcieLinkSpeed=0x80000004`
and admitted work only after half a second of samples at 8 GT/s with no new
error. The two options did not prevent the drops. They are not defaults here,
and the tool has no observer: it does not gate anything on the link.

## Limits

- On a kernel whose `trust` cannot name the driver, the tool has to clear the
  other candidates first, and a host that uses Nouveau for another card cannot
  attach an NVIDIA card.
- With the `nvidia` module already loaded for another card, the tool leaves the
  module and this card's device node to NVIDIA's own tools, and counts any
  NVIDIA client as a reason not to detach.
- Two things are taken from one bench setup and not established in general:
  that an idle, bound `nvidia` has a use count of zero once `nvidia-uvm` is
  unloaded, and that the first card of a fresh driver instance is minor 0. If
  the first is wrong somewhere, detach refuses when it need not.
- The kernel change that lets `trust` name the driver exists as patch 0024 on
  the `named-trust` branch. It compiles; it has not been built into a kernel
  or run.
- Other NVIDIA cards, the trackpad-side port, sleep with the card attached and
  a display on the card have not been run.
