# sl7-egpu

Attach and detach one external GPU on a Microsoft Surface Laptop 7 15"
(`microsoft,romulus15`) running Linux with the USB4 driver series from
[surface-laptop-7-usb4](https://github.com/fidecastro/surface-laptop-7-usb4).

> **There is no DMA protection.** On retail firmware Linux runs at EL1 and has
> no IOMMU for devices behind the USB4 ports. A card you attach with this tool
> can read and write all of the laptop's memory. The kernel driver therefore
> holds every function behind a dock (no driver, bus mastering off) until you
> name one; this tool is how you name it, and how you put it back. Use it only
> with hardware you trust. A stock Nouveau probe of a Tesla P4 reset the laptop.

    ./sl7-egpu status
    sudo ./sl7-egpu attach                      # the one held GPU, its stock driver
    sudo ./sl7-egpu attach --driver nvidia --module-dir DIR
    sudo ./sl7-egpu detach

`status` reads sysfs only. `attach` authorises the dock for PCIe, trusts one
function, and undoes everything if a step fails. `detach` refuses while a
program still uses the card, then withdraws trust, verifies the hold, and
deauthorises the dock so it can be unplugged. Work that could not be undone is
recorded under `/run/sl7-egpu/` and retried by the next `detach`.

One Python file, standard library only. It needs root for anything but
`status`.

## What has been run

| Card | Driver | Port | Result |
|---|---|---|---|
| Radeon Pro WX 2100 | `amdgpu` | hinge, `--msi` | Offscreen render verified with this tool (64 of 64 pixels), audio function left held, clean detach |
| Tesla P4 | NVIDIA 580.196.11, proprietary | trackpad, `--no-msi` | Checked CUDA transfer with this tool |
| Tesla P4 | NVIDIA 580.196.11, proprietary | hinge, MSI | Bound and got its MSI with this tool; CUDA not yet run with the tool on this port |

One dock (AOOSTAR AG03). Details, limits and what the link does at open and
close: [docs/nvidia.md](docs/nvidia.md).

## Requirements

- The kernel series above. `attach --driver nvidia` needs its `trust`
  attribute to accept `<function> <driver> reserve` (listed in `trust_forms`).
- For NVIDIA: the proprietary modules built for the running kernel. They are
  not part of this repository.

## Tests

    python3 tests/fixtures

57 cases against a simulated sysfs and a stand-in kernel: no hardware, no root.

## Licence

MIT. Bench work done with OpenAI Codex; the tool written with Claude Fable 5.2.
Every test ran on the author's own laptop.
