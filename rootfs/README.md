# rootfs/

Lumen's Debian userland. **Stage 1 base: Droidian's prebuilt rootfs** (DECISIONS 018).

| | Pinned |
|---|---|
| Release | Droidian `101.20251130` (stable, 2025-12-07) |
| Rootfs | `droidian-OFFICIAL-phosh-phone-rootfs-api33-arm64-101.20251130_20251207.zip`, sha256 `641c3662b1808d2ab529ac836f4717d20c8adf149d407090aac308de8ce86f61` |
| Devtools | `droidian-devtools-api33-arm64_20251207.zip`, sha256 `f5541844fea984f5c372981852cac9655bb4e1dabcb7099010467d3653a471a4` |
| Base | Debian trixie + Droidian packages (`releases.droidian.org`), Phosh (temporary bring-up shell) |

Droidian's newest adaptation is **API 33** (Android 13); our Halium/vendor is **API 36** (Android 16).
The API level only selects `adaptation-hybris-apiNN` (HAL clients: `ofono-binder-plugin`
radio, `bluebinder`, PulseAudio droid audio, quirks) and `android-system-gsi-NN`. We replace the
latter with our Halium 16 GSI (`halium/`). The HAL clients get fixed per service in Stage 2.

Extra modules our kernel needs that Android's loader skips (`pptp`, `ppp_mppe`, `l2tp_ppp`) go
in `/lib/modules/$(uname -r)/` here (see `kernel/README.md`).
