# A Tesla P4 with NVIDIA's driver, for compute

`sl7-egpu attach --driver nvidia` binds one held NVIDIA card behind a dock to
NVIDIA's proprietary driver, for CUDA and NVML with no display. `sl7-egpu
detach` puts it back. Nothing in the kernel driver is specific to NVIDIA or to
any dock: this is userspace, and it only uses the `trust`, `distrust` and
`trusted` attributes and the two host parameters.

There is no IOMMU for tunnelled PCIe on this laptop at EL1. A trusted card can
read and write all memory. Plugging a dock in, and recognising which dock it
is, never grants trust by default; only an explicit `attach` (or an explicit
dock+card entry you add to `/etc/sl7-egpu/auto.conf` when opt-in auto mode is
enabled) does.

## What has been run

All on a Surface Laptop 7 15", AOOSTAR AG03, a cooled Tesla P4 (`10de:1bb3`),
NVIDIA 580.196.11 for Linux aarch64, unmodified and built against the running
kernel, and a kernel with the USB4 series including the named-driver `trust`
forms.

| Port | Interrupt | Result with this tool |
|---|---|---|
| Hinge | MSI (the default) | Checked CUDA transfer through the automatic attach on a real plug: 16 KiB uploaded, a kernel run on the card, 16 KiB downloaded, **4,096 of 4,096 words** matched; NVML reported 7.5 GiB; link at 8 GT/s x4 throughout the work; `detach` refused while the client held the card. Three earlier bench attempts had stopped before CUDA on post-open aggregate root counter ticks while the card's counter was already flat, and one stopped on a single root-local replay timeout during context creation |
| Trackpad | `--no-msi` (this port has no MSI at EL1) | First attempt stopped at CUDA context creation on one new replay timeout. After power-cycling the enclosure: 16 KiB uploaded, a kernel run on the card, 16 KiB downloaded, **4,096 of 4,096 words** matched on the CPU; NVML reported 7.5 GiB; link stayed at 8 GT/s x4 with flat counters throughout compute |

On the passing run, `detach` refused with the control device open and again
with a live CUDA context, and trust and the binding survived both refusals.
After the client exited, detach restored the hold with bus mastering off and
the runtime power setting, unloaded `nvidia-uvm` and `nvidia`, and the dock
was deauthorised with native USB back. The last close returned in about 0.3 s
on the shared legacy interrupt.

Separately, on the hinge port and with a research bench rather than this tool:
6,127 checked CUDA launches in one session over 90 s.

Any other card is refused unless `--unverified` is given. The fixtures in
`tests/fixtures` run the tool against a simulated kernel with no hardware.

## Before

- NVIDIA's `nvidia.ko` and `nvidia-uvm.ko`, built for the running kernel.
  They are proprietary and are not part of this repository. Either install
  them so `modprobe nvidia` finds them, or name their directory with
  `--module-dir`.
- NVIDIA's userspace libraries of the same release, for the programs that will
  use the card.
- The dock plugged in, enclosure powered, work saved. On the trackpad-side
  port add `--no-msi`: that port has no MSI when Linux runs at EL1.

## Attach

    sudo ./sl7-egpu attach --driver nvidia --module-dir /path/to/modules

In order, and undone in reverse if any step fails:

1. Authorises the dock for PCIe with the admission parameter set only for that
   moment. Each endpoint function behind it starts held.
2. Picks the held NVIDIA function (or the one named) and checks it is a card
   this path has been run with.
3. Works out how `nvidia`, and nothing else, will get the card. NVIDIA's
   module does not stay loaded unless it probes a card while it registers
   ("No NVIDIA devices probed", `ENODEV`), and a held card is not offered to
   it. So the order depends on whether the module is already loaded, and the
   tool says which case it is in:
   - **`nvidia` not loaded** (the normal case on this laptop): the card is
     reserved for `nvidia` first, by writing `<function> nvidia reserve` to
     `trust`, and the module is loaded after that. No other driver can probe
     the card at any point, in whatever order drivers register; Nouveau is
     not unloaded or touched. This needs a kernel whose `trust_forms`
     attribute lists `function driver reserve`. **On a kernel without it
     the attach is refused here**, before anything is changed. Before
     reserving, the tool checks with `modinfo` that the module lists the
     card, because the kernel cannot check a driver that is not registered.
   - **`nvidia` already loaded for another card:** it is used only if it
     reports the MSI setting this attach needs; `--option` and `--module-dir`
     are refused, since they could not take effect. Where the kernel lists `function driver` the tool
     writes `<function> nvidia` and the kernel binds that driver or none.
     Without it, the tool unloads any other loaded module that would claim
     the card and reloads it at detach, refuses if that module drives another
     device, and stops if it cannot read the list of candidates or udev does
     not settle; a driver that registers between the last check and the bind
     could still win there.
4. Sets the card's runtime power control to `on`, sets `trusted_msi` to what
   this attach asks for (`Y`, or `N` with `--no-msi`, whatever the host had),
   writes to `trust`, and puts `trusted_msi` back.
5. Loads `nvidia`, if it was not loaded, with
   `NVreg_ModifyDeviceFiles=0 NVreg_EnableMSI=1` and any `--option`; it binds
   the reserved card as it registers. Checks that `nvidia` bound, and that
   the driver now reports that MSI setting (`/proc/driver/nvidia/params`;
   unreadable counts as wrong). This is before any program opens the card.
6. Makes `/dev/nvidiactl`, and `/dev/nvidia0` when this attach started the
   driver and the card is its only device, loads `nvidia-uvm` and makes its two
   nodes. They are root-only unless `--group` names a group that may use the
   card.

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

Options: `--no-msi` (legacy interrupt, required on the trackpad-side port. On
the hinge port an early bench run hung at the last close on a shared legacy
interrupt during a burst of corrected errors; the one trackpad-side run closed
in about 0.3 s), `--no-uvm` (NVML only),
`--group GROUP`, `--option KEY=VALUE` (repeatable, passed to the module),
`--unverified`.

## Detach

    sudo ./sl7-egpu detach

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
- It drops again at the last close, on either port and in either interrupt
  mode, and corrected errors keep being counted
  after the close has returned, for as long as the link stays at 2.5 GT/s.
- A link that stays low is recovered by power-cycling the enclosure. `status`
  and `detach` print the speed and the corrected-error count of the card and
  of the slot.
- The link also drops to 2.5 GT/s when the card sits idle, with a program
  still holding it open: seen about 5 to 10 s after the last activity, and it
  was back at 8 GT/s while the next program used the card.
- At 2.5 GT/s the card reports corrected replay errors continuously. Each one
  used to raise an interrupt at the root port: about 7,000 a second after a
  close, 40,000 a second on a link that had stayed low, all on the CPU that
  serves most of the laptop's interrupts. The laptop turned sluggish, the
  trackpad stalled, and the video decoder hung in its power-down until the
  card was detached. `attach` now turns the root port's corrected-error
  interrupt off before it trusts the card (measured: 40,763 a second before,
  0 after, through two opens). The errors still happen and are still
  corrected by the hardware; the kernel no longer counts them, and `status`
  says so. Uncorrected errors still interrupt. The setting lasts as long as
  the tunnel: a newly authorised dock starts with the interrupt on.

## Bench settings, for reproduction only

The bench loaded the driver with
`--option NVreg_EnablePCIeGen3=1 --option NVreg_RegistryDwords=RMPcieLinkSpeed=0x80000004`
and admitted work only after half a second of samples at 8 GT/s with no new
error. The two options did not prevent the drops. They are not defaults here,
and the tool has no observer: it does not gate anything on the link.

## Limits

- On a kernel whose `trust` lacks the `reserve` form a card cannot be attached
  unless `nvidia` is already loaded for another card.
- With the `nvidia` module already loaded for another card, the tool leaves the
  module and this card's device node to NVIDIA's own tools, and counts any
  NVIDIA client as a reason not to detach.
- Two things are taken from one bench setup and not established in general:
  that an idle, bound `nvidia` has a use count of zero once `nvidia-uvm` is
  unloaded, and that the first card of a fresh driver instance is minor 0. If
  the first is wrong somewhere, detach refuses when it need not.
- With `reserve`, the kernel takes the driver's name on trust: it cannot read
  the ID table of a driver that is not registered. The tool's `modinfo` check
  stands in for that.
- Each port has passed once or twice, not many times. Other NVIDIA cards,
  sleep with the card attached and a display on the card have not been run.
- A reused, already loaded `nvidia` (a second NVIDIA card) has only been run
  against fixtures.
