# sl7-egpu

**TL;DR:** A working, no-nonsense eGPU switch for a **sovereign yet responsible Surface Laptop 7 owner** running Linux. Retail firmware keeps Linux out of the PCIe IOMMU at EL1, so the kernel USB4 driver won't silently auto-bind whatever random Thunderbolt hardware gets plugged in — and it shouldn't. `sl7-egpu` puts *you* in charge: explicitly trust the one external GPU function you own, bind stock `amdgpu` or proprietary `nvidia` cleanly, block accidental detaches while a render or CUDA client is still running, and return everything safely to inert before you pull the cable. One dependency-free Python file, tested on real AMD and NVIDIA hardware, backed by 75 automated fixture tests.

Attach and detach one external GPU on a Microsoft Surface Laptop 7 15" (`microsoft,romulus15`) running Linux with the USB4 kernel series from [`surface-laptop-7-usb4`](https://github.com/fidecastro/surface-laptop-7-usb4).

> **There is no DMA protection at EL1.** On retail firmware Linux runs at EL1 and has no IOMMU for devices behind the USB4 ports. A card you attach with this tool can read and write all of the laptop's memory. The kernel driver therefore holds each tunnelled endpoint function (no driver, bus mastering off) until you explicitly name one; this tool is how you name it, and how you put it back. Use it only with hardware you own and trust. A stock Nouveau probe of a Tesla P4 reset the laptop (`attach --driver nvidia` uses the kernel's named-driver reservation so Nouveau never touches the card).

---

## Quick usage

```bash
./sl7-egpu status
sudo ./sl7-egpu attach                                 # attach the held GPU with its stock driver (e.g. amdgpu)
sudo ./sl7-egpu attach --msi                           # enable DesignWare MSI (hinge-side port)
sudo ./sl7-egpu attach --driver nvidia --module-dir DIR
sudo ./sl7-egpu detach
```

- `status` reads sysfs only (no root needed).
- `attach` authorises the dock for PCIe, explicitly trusts one GPU endpoint function, binds its driver, and rolls everything back in reverse if any step fails.
- `detach` refuses while a program still has the card open (DRM graphics or NVIDIA compute/NVML), then withdraws trust, verifies the function is held with bus mastering off, and deauthorises the dock so it is safe to unplug. Any cleanup that could not finish is recorded under `/run/sl7-egpu/` and retried by the next `detach`.

One Python file, standard library only. Root is required for everything except `status` and `docks`.

## Installing & optional auto-attach

```bash
sudo ./install.sh                  # installs sl7-egpu to /usr/local/bin
sudo ./install.sh --enable-auto    # optional: udev + systemd hooks for allowlisted dock+card pairs
```

Automatic attach is **off by default** and requires a root-owned `/etc/sl7-egpu/auto.conf` matching **both** a specific dock and a specific GPU ID (unlisted docks are untouched; a listed dock with a different card is released back to held). **Status:** `install.sh` and `--enable-auto` are tested against fixtures only and have not yet been run on hardware. See [docs/auto.md](docs/auto.md) for setup, systemd sleep/shutdown hooks, and security trade-offs.

---

## What has been verified on hardware

Measured on a 15-inch Surface Laptop 7 with an AOOSTAR AG03 dock:

| Card | Driver & setup | Port | Result with `sl7-egpu` |
| --- | --- | --- | --- |
| **Radeon Pro WX 2100** | Stock `amdgpu`, PCIe DPM disabled (`amdgpu.ppfeaturemask=0xfff7bffb`) | Hinge, `--msi` | Verified offscreen render (**64/64 pixels**, 45 MSIs, 0 AER errors), sibling audio function left held, busy-detach refusal verified, clean detach |
| **Tesla P4** (cooled) | NVIDIA `580.196.11` arm64 (proprietary) | Trackpad, `--no-msi` | Verified CUDA transfer (**4,096/4,096 words**, 7.5 GiB NVML, Gen 3 ×4 flat counters during compute), busy-detach refusal verified (open control device & live CUDA context), clean detach |
| **Tesla P4** (cooled) | NVIDIA `580.196.11` arm64 (proprietary) | Hinge, default MSI | Verified CUDA transfer through the automatic attach on a real plug (**4,096/4,096 words**, 7.5 GiB NVML, Gen 3 ×4 during compute, dedicated MSI), busy-detach refusal verified, clean detach. A separate 90 s run of 6,127 launches on this port used the research bench |

Busy-detach checks were verified on the P4 on both ports and on the hinge Radeon.

For full NVIDIA walkthrough, `--no-msi` guidance, and dock open/close link behavior, see [docs/nvidia.md](docs/nvidia.md). For full hardware measurements and the EL1/EL2 DMA audit, see [`surface-laptop-7-15in-facts`](https://github.com/fidecastro/surface-laptop-7-15in-facts).

---

## Requirements

- The kernel series from [`surface-laptop-7-usb4`](https://github.com/fidecastro/surface-laptop-7-usb4) (`v0.1.0-alpha` or later). `attach --driver nvidia` requires the kernel's `trust` attribute to support `<function> <driver> reserve` (listed in `trust_forms`).
- For AMD on the AOOSTAR AG03 dock: disable AMD PCIe dynamic power management (`amdgpu.ppfeaturemask=0xfff7bffb` at module load / boot) to keep the card-facing link at Gen 3 ×4 without link-down error storms.
- For NVIDIA: the proprietary `nvidia.ko` and `nvidia-uvm.ko` modules built for your running kernel, plus matching userspace libraries. They are not included in this repository.

---

## Tests

```bash
python3 tests/fixtures
```

75 automated fixture tests against a simulated sysfs and stand-in kernel: no dock, no GPU, no root required.

---

## Credits & Licence

- **Claude Fable 5.2** — `sl7-egpu` design, implementation, installer/auto-attach hooks, and fixture suite.
- **OpenAI Codex** — physical AMD/NVIDIA hardware validation, edge-case testing, and independent fixture verification.
- **Antigravity / Neon (Google Gemini)** — safety review, cross-repo documentation, and release communications.
- **Grok** — independent technical review and measurement precision checks.

Every hardware test ran on the author's own laptop. Licensed under MIT ([LICENSE](LICENSE)).
