# uefi-protocol-lister

A small UEFI application (Rust + [uefi-rs](https://crates.io/crates/uefi) 0.39)
that probes the boot-services handle database and reports whether each of the
following protocols is present:

| # | Item                                   | Result |
|---|----------------------------------------|--------|
| 1 | `EFI_RNG_PROTOCOL`                      | Presence + list of supported RNG algorithms (`get_info`) |
| 2 | `EDKII_WIFI_PROFILE_SYNC_PROTOCOL`     | Presence, probed by GUID `399a2b8a-c267-44aa-9ab4-30588cd22dcc` (EDK2 `NetworkPkg`) |
| 3 | `WIFI_MGR_NETWORK_PROFILE`             | **Not a protocol** — see note below |

### Note on `WIFI_MGR_NETWORK_PROFILE`

This is *not* a UEFI protocol. It is an internal EDK2 data structure
(signature `'WMNP'`) used inside `NetworkPkg/WifiConnectionManagerDxe`. It has
no protocol GUID and therefore never appears in the handle database, so it
cannot be probed at runtime. The app prints this fact explicitly.

## Build

```sh
make            # debug build  -> target/x86_64-unknown-uefi/debug/uefi-protocol-lister.efi
make release    # optimized    -> target/x86_64-unknown-uefi/release/uefi-protocol-lister.efi
make clean
```

The target `x86_64-unknown-uefi` is selected by default via
[.cargo/config.toml](.cargo/config.toml), so plain `cargo build` also works.
Install the target once with `rustup target add x86_64-unknown-uefi`.

## Run (QEMU)

```sh
make run                    # boots the debug build in QEMU with OVMF
make run EFI=target/x86_64-unknown-uefi/release/uefi-protocol-lister.efi
```

Requirements: `qemu-system-x86_64`, an OVMF firmware image (default
`/usr/share/ovmf/OVMF.fd`, override with `make run OVMF=/path/to/OVMF.fd`), and
`mtools` (`mformat`/`mmd`/`mcopy`). A `virtio-rng-pci` device is attached so
`EFI_RNG_PROTOCOL` is present to demonstrate the RNG-info path.

Example output:

```
 UEFI Protocol Lister
[1] EFI_RNG_PROTOCOL & rng info
  [FOUND]  EFI_RNG_PROTOCOL present on 1 handle(s)
           GUID: 3152bca5-eade-433d-862e-c01cdc291f44
           Supported RNG algorithms (1):
             - EFI_RNG_ALGORITHM_RAW [e43176d7-b6e8-4827-b784-7ffdc4b68561]
[2] EDKII_WIFI_PROFILE_SYNC_PROTOCOL
  [ABSENT] EDKII_WIFI_PROFILE_SYNC_PROTOCOL not found
           GUID: 399a2b8a-c267-44aa-9ab4-30588cd22dcc
[3] CPU control registers (SSE/XMM)
cpu: CR0.MP[1]=1 CR0.EM[2]=0 CR4.OSFXSR[9]=1 CR4.OSXMMEXCPT[10]=1
```

## Samples & RESULT.md

Each PC is captured as a directory under `samples/<name>/` containing:

| file | how to produce it | used for |
|------|-------------------|----------|
| `info.txt`   | serial/console output of this app on the target | EFI_RNG_PROTOCOL, CR0/CR4 bits |
| `smbios.txt` | UEFI Shell `smbiosview` output                  | Manufacturer / ProductName / Version / SKUNumber / ProcessorVersion / BiosVendor / BiosVersion |
| `dh-v.txt`   | UEFI Shell `dh -v` (optional)                   | reference only |

UTF-16 captures (as saved by the UEFI Shell) are decoded automatically.

```sh
make load_sample SAMPLE=samples/260715-01
```

appends (or updates) one row in [RESULT.md](RESULT.md) with columns:

`sample, Manufacturer, ProductName, Version, SKUNumber, ProcessorVersion,
BiosVendor, BiosVersion, EFI_RNG_PROTOCOL, CR0.MP[1], CR0.EM[2],
CR4.OSFXSR[9], CR4.OSXMMEXCPT[10]`

Columns whose source line is missing from an older capture show `-`; re-run the
app on that PC to refresh its `info.txt`.
