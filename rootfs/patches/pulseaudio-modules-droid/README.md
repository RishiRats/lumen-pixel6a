# pulseaudio-modules-droid patches

Two patches that give the Pixel 6a working audio. Without them the device has no
usable output sink at all: its `primary output`, `deep buffer` and
`mmap_no_irq_out` mix ports accept `AUDIO_FORMAT_PCM_FLOAT` and nothing else,
which the module could not express, so every `open_output_stream()` was refused
and the audio HAL never ran its speaker bring-up. See `docs/DECISIONS.md` 048-050.

## Base — pinned

    repo:   https://github.com/droidian/pulseaudio-modules-droid-modern
    branch: droidian
    commit: 935726a  ("[packaging] Handle the switch to meson")

That commit is exactly what Droidian ships as
`pulseaudio-modules-droid-modern 14.2.103-1+droidian0+git20240829212213.935726a`,
so building it keeps Droidian's own additions — notably the `voice_virtual_stream`
module argument that `/etc/pulse/default.pa` passes. The patches also apply to
upstream `mer-hybris/pulseaudio-modules-droid` tag `14.2.103`, but that build
lacks those additions and PulseAudio then fails to parse its own config line.

## The patches

- `0001` — add `AUDIO_FORMAT_PCM_FLOAT` to both conversion tables: the numeric one
  so a PA float sample spec converts to a HAL format at all, and the string one so
  `format="AUDIO_FORMAT_PCM_FLOAT"` in the vendor policy XML is recognised.
- `0002` — let `compatible_port()` fall back to a format the port does offer, as it
  already does for sample rate and channel count, and make the result consistent:
  record the negotiated spec in `output->sample_spec` (the input path already did)
  and recompute the HAL format afterwards. Without the recompute the HAL opens a
  PCM_16_BIT stream while PulseAudio feeds it float32, which is audible as a loud
  buzz whose level ignores the signal.

Both directions need this: the outputs are float-only while `primary input` is
`PCM_16_BIT`, so no single `format=` argument suits the whole card.

## Build (on the phone — it is Debian arm64, so no cross-compiling)

    sudo apt-get install -y --no-install-recommends \
        meson libasound2-dev pulseaudio-pulsecore-dev libhybris-dev \
        android-headers-30 libltdl-dev
    git clone -b droidian https://github.com/droidian/pulseaudio-modules-droid-modern
    cd pulseaudio-modules-droid-modern && git checkout 935726a
    git am /path/to/rootfs/patches/pulseaudio-modules-droid/*.patch
    echo 14.2.103 > .tarball-version          # git-version-gen needs a version
    meson setup build --prefix=/usr -Dmodlibexecdir=/usr/lib/pulse-14.2/modules
    ninja -C build

`meson` needs no `-Dandroid-headers=`: `android-headers-30` provides a pkg-config
file called plain `android-headers`.

## Install

Copy these six files over `/usr/lib/pulse-14.2/modules/`:

    libdroid-util.so libdroid-sink.so libdroid-source.so
    module-droid-card.so module-droid-sink.so module-droid-source.so

The originals are kept at `/var/backups/lumen-padroid-orig/`, and the package is
`apt-mark hold`-ed so an upgrade cannot silently replace the module and take the
sound away.

## Verifying it, without ears

The microphone works, so the phone can record its own speaker:

    parecord --device=source.primary_input --file-format=wav --rate=48000 \
             --channels=1 /tmp/r.wav &
    paplay /tmp/tone.wav

A Goertzel filter over the recording gives the energy at the tone's frequency
against a neighbouring one. Working output on a 440 Hz tone reads roughly
440 Hz ~1050 against 1500 Hz ~0.4 at full volume, and about 11x less at 25%.
Broken output reads 440 Hz ~3 against 1500 Hz ~15. Take a silence control first:
the noise floor is about rms 12.
