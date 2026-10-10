# kernel/

Pixel 6a (`bluejay`, gs101) kernel: Google's Kleaf tree, branch
`android-gs-bluejay-6.1-android16` (Linux 6.1, GKI `android14-6.1`).

- `manifest-pinned.xml`: exact revisions of every project (from `repo manifest -r`).
  Reproduce with `KERNEL_MANIFEST=pinned scripts/kernel-sync.sh`.
- Halium config fragments and the patch series will live here (Stage 1), never a forked tree.

The phone's stock kernel is `6.1.145-android14-11-gfa1d6308d1fe-ab14691759`. The tree's
default build downloads Google's prebuilt GKI (`13202960`). We build the GKI from source
(`--config=use_source_tree_aosp`) because Halium needs core config changes.
