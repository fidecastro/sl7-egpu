# Automatic attach

With this mode on, plugging in a dock you have listed attaches the card you
have listed for it, with no command typed. It is off unless you turn it on.

**Status: written and tested against fixtures only. It has not been run on
hardware.** In particular, sleep with a card attached and pulling the cable
while a GPU driver is bound have never been tested, by hand or otherwise.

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

## Limits

- **Unplugging is still yours to do properly.** Run `sudo sl7-egpu detach`
  before pulling the cable. Nothing can run before a cable is pulled.
- Whether the plug event fires again after wake has not been checked on
  hardware. If it does not, `sudo sl7-egpu auto` after wake attaches.
- If the card's link comes up degraded, the attach may fail; power-cycle the
  enclosure and plug it in again.
- NVIDIA's modules must match the running kernel. After a kernel update,
  rebuild them, or the automatic attach fails (cleanly) until you do.

    sudo ./install.sh --disable-auto     # hooks off, command and list kept
