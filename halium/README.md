# halium/

The Android side of Lumen: the **Halium 16 GSI** (generic arm64 system image) that runs the
phone's vendor HALs inside an LXC container (`/var/lib/lxc/android/android-rootfs.img`).

We **download** it instead of building it (DECISIONS 017). UBports' Jenkins builds it from
Halium's `halium-16.0` manifest:

| | Pinned build |
|---|---|
| CI job | `ci.ubports.com` → UBportsCommunityPortsJenkinsCI → `jenkins-ci/generic_arm64` → `halium-16.0` |
| Build | **#98** (`20261009-13925`), built 2026-10-10 |
| Artifact | `halium_halium_arm64.tar.xz`, sha256 `145acedb46318a864254f84733734db7b11ae629b121cbc9a2c87d5e9d907a76` |
| Contents | `system/var/lib/lxc/android/android-rootfs.img` (ext4, 438 MB) |
| Android | 16, SDK 36, `BP4A.251205.006`, security patch 2026-10-01, `userdebug` (LineageOS-based `halium_arm64`) |
| Sources | `gsi-used-repos-98.txt` (2,618 project revisions) |

Download URL (build number pinned):

    https://ci.ubports.com/job/UBportsCommunityPortsJenkinsCI/job/ubports%252Fporting%252Fcommunity-ports%252Fjenkins-ci%252Fgeneric_arm64/job/halium-16.0/98/artifact/halium_halium_arm64.tar.xz

Same image LuneOS's bluejay port uses. Our vendor image is Android 16 (`CP1A.260405.005`), so
system and vendor are the same major version.

**Risk to watch:** Jenkins may prune old builds. Keep a copy of the pinned tarball
(`~/lumen-work/halium/gsi-98/`), and if build 98 disappears, re-pin to a newer one rather than
building it ourselves.
