# rootfs/nethunter/

> **READ THIS FIRST (DECISIONS 070, 2026-11-04).** The plan below -- Kali rolling as the **base
> system** with Droidian's hybris layer grafted on -- **does not work and cannot be made to work.**
> Droidian's `libhybris-common1` declares `libc6 (>> 2.41), libc6 (<< 2.42)`: a hand-written exact
> pin to glibc 2.41, because libhybris reads glibc's private pthread TLS layout. Every Kali branch
> ships glibc **2.43**. glibc cannot be downgraded under Kali, and porting libhybris's TLS shim
> would put the GPU, the HALs, audio and the modem at risk while DECISIONS 067 is still open.
>
> **What is actually used:** stage 1 only. Upstream's device-independent recipe still builds the
> Kali arm64 rootfs we want, and that tarball is now the **tooling root** -- extracted to
> `/userdata/kali-rootfs` on the phone and entered with `phone/lumen-kali`, where Kali brings its
> own glibc and the hybris layer outside keeps the one it needs.
>
> **What is dead:** `bluejay-hybris.yaml`, `apt/` and `keyrings/` -- stage 2's graft. They are kept
> as the record of the attempt and of how to address the Droidian snapshot archive, which is still
> useful knowledge.
>
> Phosh was attempted too and does not work yet; see DECISIONS 070 for the three faults fixed and
> the one that remains (phoc stalls before creating its Wayland socket).

NetHunter Pro for bluejay: **Kali rolling arm64 + Phosh + the NetHunter tool
set**, on Lumen's boot chain. See `docs/DECISIONS.md` 068 for why, and for what
this is not.

There is no upstream NetHunter Pro image for the Pixel 6a and there cannot
easily be one: NetHunter Pro is a **mainline-Linux** distribution (all eight
supported devices are mainline ports with real DRM/KMS), while bluejay is
Tensor `gs101` on a downstream vendor kernel with Halium/libhybris. So we
assemble it: upstream's userland, our device adaptation.

## Pinned upstream

| | Pinned |
|---|---|
| Recipes | `gitlab.com/kalilinux/nethunter/build-scripts/kali-nethunter-pro` @ `82b0e38` |
| Kali | `kali-rolling`, mirror `http://http.kali.org/kali` |
| Droidian | snapshot **`101.20251130`** (same release `rootfs/README.md` pins) |

Upstream's recipes are debos, forked from Mobian's. The useful part for us is
that `build.sh -v rootfs -a arm64` runs `rootfs.yaml`, which ends in
`action: pack` and emits a **device-independent** `rootfs-rolling-arm64.tar.xz`.
Their `image.yaml` is the part we discard -- it only partitions a disk and
installs a mainline kernel.

## The pipeline

    scripts/make-nethunter-rootfs.sh ~/lumen-work/nethunter-pro/nethunter-rootfs.img

Three stages, each skippable (`STAGE=1|2|3`):

1. **upstream** -- `build-in-container.sh --variant rootfs --arch arm64`.
   The slow stage: a full Kali+Phosh+tools install, *emulated*, because the
   build host is amd64 and the target arm64. Upstream recommends building on an
   arm64 host for this reason.
2. **graft** -- `bluejay-hybris.yaml` unpacks that tarball, adds the Droidian
   snapshot archive, installs the HAL clients, lays down `rootfs/overlay/`,
   repacks. Debos only exposes the recipe's own directory to the build VM, so
   the driver stages a tree; don't run debos against the git tree directly.
3. **assemble** -- unpack into a flashable ext4 `rootfs.img` with the Halium 16
   GSI beside it, rootless via `fuse2fs -o fakeroot`.

Both debos stages need `/dev/kvm` (mode 666 here, so no `kvm` group membership)
and roughly 23 GB free. On Fedora they also need the recipe tree relabelled for
SELinux -- the driver does this with `chcon -Rt container_file_t`, which works
without root; without it `build.sh` fails with a bare `Permission denied`.

Note stage 3 is **optional**: deployment does not go through
`scripts/make-userdata.sh` or `fastboot flash` any more. See "Deploying" below.

## Deploying (no flashing, DECISIONS 069)

The phone's root is a loop device backed by a plain file on a filesystem the
running system can write:

    /dev/sda27 on /userdata   ext4 rw   109G, 73G free
    /dev/loop0 on /                     <- /userdata/rootfs.img
    /userdata/android-rootfs.img        the Halium 16 GSI, already in place

So the new userland is built as a **second file beside the first** and selected
by renaming:

    scripts/deploy-nethunter.sh ~/lumen-work/nethunter-pro/nethunter-bluejay-arm64.tar.xz
    scripts/deploy-nethunter.sh ~/lumen-work/nethunter-pro/nethunter-bluejay-arm64.tar.xz --switch

The first run is non-destructive: it copies the tarball over, assembles
`/userdata/rootfs-nethunter.img` on the phone, and reuses the GSI already there.
Only `--switch` renames the images and reboots. Rollback is two renames.

This matters because `~/lumen-work/userdata/userdata-sparse.img` is **not** a
usable fallback: it dates from 2026-10-10 and predates the AoC audio work, the
whole modem chain, the shell install and `/var/lib/lumen`. The real fallback is
the live image, and this approach keeps it on the device. It also moves
assembly onto the phone, which has far more free space than the build laptop.

## Why a third archive, and how it is pinned

Upstream already blends two archives: Kali plus **Mobian**, with
`scripts/setup-apt.sh` pinning `alsa-ucm-conf`, `libqrtr1`, `qrtr-tools` and
`protection-domain-mapper` to Mobian at priority 700 over Kali's 600. We need
the same pattern for **Droidian**, which is the only archive shipping the
hybris layer.

`apt/preferences.d/80-droidian-hybris` inverts Droidian's own pinning.
Droidian's `10-droidian` pins `Package: *` from `o=Droidian` at **1002**, which
would bury Kali's archive and leave us with Droidian-plus-Kali-tools instead of
NetHunter Pro. So Droidian defaults to **100** (below Kali) and only the named
groups are raised to 1002.

### Addressing the archive without `apt-transport-droidian`

Droidian's images use `droidian+http://releases.droidian.org/`, a custom apt
transport (`apt-transport-droidian`, an aarch64 ELF method) that rewrites
requests into `/snapshots/<Acquire::Droidian::Version>/`. It cannot be
bootstrapped from a Kali rootfs -- the package lives in the archive it is needed
to reach -- and plain paths at the archive root return **403**:

    http://releases.droidian.org/dists/rolling/InRelease               -> 403
    http://releases.droidian.org/snapshots/101.20251130/.../InRelease   -> 200

So `apt/sources.list.d/droidian.sources` addresses the snapshot directly. No
transport needed, and the version is pinned explicitly. Note HTTPS is **not**
served on that host (port 443 closed); what we trust is the InRelease
signature, verified against `keyrings/droidian.gpg` (`droidian-archive-keyring`,
extracted from the pinned Droidian rootfs).

## Known ABI conflicts

Kali rolling is not Debian trixie, and Droidian 101 is built for trixie. glibc
runs the forgiving direction (Droidian binaries built against 2.41 run on Kali's
2.43), but two stacks are version-locked and are the real exposure:

| | Kali rolling | Droidian 101 | Why it matters |
|---|---|---|---|
| `pulseaudio` | 17.0 | 14.2 | PulseAudio modules are ABI-locked to the server they were built against. A `module-droid` for 14.2 will not load into a PA 17 server. |
| `ofono` | 2.19 | 1.29+git11 | `ofono-binder-plugin` is built to oFono 1.29's plugin ABI. |
| `libc6` | 2.43 | ~2.41 | Fine -- forward compatible. |
| `phosh`/`phoc` | 0.58.0 | own fork | Kali's is used. `adaptation-hybris-phosh` is deliberately **not** installed: it depends on Droidian's phosh fork and would drag it over Kali's. |

**First attempt** is therefore to take the *whole* PulseAudio and oFono stacks
from Droidian rather than forward-port our patches -- cheaper, and glibc allows
it. If apt cannot solve that against Kali's Phosh dependencies, the fallback is
to forward-port DECISIONS 048/049 (`rootfs/patches/pulseaudio-modules-droid/`)
onto a `module-droid` release that targets PA 17, and rebuild
`ofono-binder-plugin` against oFono 2.19.

Droid audio has no PipeWire equivalent, so `scripts/setup-bluejay.sh` masks
`pipewire`, `pipewire-pulse` and `wireplumber` for all user sessions and enables
PulseAudio instead.

## What is retired

The custom Qt/QML tile shell. Phosh replaces it, which is what NetHunter Pro
actually looks like. The code stays in `shell/` and in git history; nothing in
this directory builds or installs it.

## The capability caveat

Independent of userland: measured on the device (DECISIONS 071), `bcmdhd4389` **advertises**
monitor mode and will even create a `mon0` interface -- but `iw dev mon0 info` then reports
`type managed`, `tcpdump` sees `link-type EN10MB` instead of radiotap, and it captures **0
packets**. That is Broadcom FullMAC behaviour: the MAC lives in firmware and there is no raw-frame
path. (Caveat: all of this was measured with `wlan0` associated, which is also why
`iw dev mon0 set channel` returns `-16`; bringing `wlan0` down first was not tested.)

So the answer for 802.11 work is an external USB-C adapter (`rtl88xxau`-class) plus OTG host mode
and those drivers in our kernel. That work is identical under either userland and is the real gate
on this being a penetration-testing phone, not the distro swap. Note the earlier claim here that
nexmon "does not cover the 4389 generation" was never verified -- treat it as unproven.
