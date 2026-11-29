# Automatic attach

With this mode on, plugging in a dock you have listed attaches the card you
have listed for it, with no command typed. It is off unless you turn it on.

**Status: run on hardware on both ports, a few times each,** with the
installer's udev rule and service and the kernel series including patch 0025.

| What | Result |
|---|---|
| Radeon Pro WX 2100, hinge side, a real plug | Bound on the first plug event; render verified (64 of 64 pixels); audio function left held |
| The same card pulled with `amdgpu` bound and idle, then replugged | The laptop carried on; the next plug finished the leftover record by itself, bound again, and a second render verified |
| Tesla P4 with NVIDIA's driver, hinge side, a real plug | Reserved, driver loaded and bound with MSI on the first plug event; a checked CUDA transfer passed (4,096 of 4,096 words); `detach` refused while the client held the card |
| Tesla P4, trackpad side, `msi = auto` | The legacy interrupt was chosen from the device tree, and the driver bound with it |
| A wrong card, an empty list, MSI forced on the trackpad side | Each refused, dock released |

Not run: sleep or shutdown with a card attached, a cable pull with a card in
use or with NVIDIA's driver bound, and CUDA on the trackpad side through the
automatic attach (it ran there through a typed `attach`).

## What it changes

Without it, plugging a dock in grants nothing: a card can touch memory only
after someone types `attach`. With it, the file `/etc/sl7-egpu/auto.conf`
stands in for that person. So:

- Only a dock **and** a card that both appear in one entry are attached. A
  listed dock with a different card in it is authorised just long enough to
  read the card's ID, with everything held, and then released. An unlisted
  dock is not touched.
- The file must belong to root and be writable by root only, or it is refused.
- There is no IOMMU, so a hostile device can present your dock's and your
  card's identity. The list keeps out accidents and unknown hardware. It does
  not stop an attacker who has the laptop in hand. If that matters to you,
  leave this mode off.

## Setting it up

    sudo ./install.sh                # the sl7-egpu command, in /usr/local/bin
    sl7-egpu docks                   # with the dock plugged in: prints its value
    sudo cp /etc/sl7-egpu/auto.conf.example /etc/sl7-egpu/auto.conf
    sudoedit /etc/sl7-egpu/auto.conf
    sudo sl7-egpu auto               # try it once by hand
    sudo ./install.sh --enable-auto  # then let plug, sleep and shutdown do it

The dock's value identifies your dock. Keep it out of anything public.

An entry:

    [tesla-p4]
    dock = <value from "sl7-egpu docks">
    card = 10de:1bb3
    driver = nvidia
    module-dir = /path/to/the/nvidia/modules

| Key | Meaning |
|---|---|
| `dock`, `card` | Required. `card` is `vendor:device` |
| `driver` | `nvidia` for NVIDIA's driver. Absent: the kernel's own driver binds |
| `msi` | `auto` (default): with a `driver`, MSI where the port has it and the legacy interrupt where it does not; without one, the host's setting. `yes` or `no` to force |
| `module-dir`, `options`, `uvm`, `group`, `unverified` | As the `attach` options of the same names; they need `driver` |

## What the hooks do

| When | What runs | If the card is in use |
|---|---|---|
| A dock is plugged in | `sl7-egpu auto` | — |
| Before sleep | `sl7-egpu detach` | The detach is refused and logged; sleep goes on and the kernel driver takes the tunnel down under the bound driver. Untested |
| At shutdown | `sl7-egpu detach` | The same |

`sl7-egpu auto` does nothing when a card is already attached, when an earlier
attach or detach left work on record, or when more than one dock is waiting.
A failed automatic attach undoes itself and leaves the dock unauthorised.
`journalctl -u sl7-egpu-auto` shows what it did and why.

## If the cable is pulled without a detach

Run `sudo sl7-egpu detach` before unplugging; nothing can run before a cable
is pulled. If it happens anyway:

- The card is gone, and the tool's record of it is left behind. The next plug
  finishes that record by itself (unloads what it loaded, removes its device
  nodes) and then attaches as usual. `sudo sl7-egpu detach` does the same by
  hand.
- If that clean-up cannot finish, for example because a program still holds
  the driver, the automatic attach stops and says so; fix the cause and run
  `sudo sl7-egpu detach`.
- Tested twice with the same idle Radeon with `amdgpu` bound, pulled at the
  hinge-side port. The laptop and its desktop carried on, and on a kernel
  with patch 0025 the next hinge plug cleared the leftover record and
  rendered again automatically (an earlier kernel revision needed a manual
  `detach` first). A pull with a card in use, or with NVIDIA's driver bound,
  has not been tested.

## Limits

- On a kernel without patch 0025 (`v0.1.0-alpha`), a freshly plugged dock
  often drops off the bus about 0.2 s after it appears and returns about
  0.7 s later, once, twice or three times before it stays (about 4 fresh
  plugs in 10, on both ports). The cause was the Thunderbolt core's retimer
  scan on the laptop's own port; with patch 0025 (`v0.1.1-alpha`), 20 fresh
  plugs in a row held. An earlier version of this tool attached on
  `v0.1.0-alpha` once the dock came back; `v0.2.0` adds a 0.6 s settling
  wait meant for that, which has been verified on `v0.1.1-alpha` but not
  re-tested on `v0.1.0-alpha`.
- Whether the plug event fires again after wake has not been checked on
  hardware. If it does not, `sudo sl7-egpu auto` after wake attaches.
- If the card's link comes up degraded, the attach may fail; power-cycle the
  enclosure and plug it in again.
- NVIDIA's modules must match the running kernel. After a kernel update,
  rebuild them, or the automatic attach fails (cleanly) until you do.

    sudo ./install.sh --disable-auto     # hooks off, command and list kept
