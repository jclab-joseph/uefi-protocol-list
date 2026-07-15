#![no_main]
#![no_std]

//! UEFI Protocol Lister
//!
//! Probes the UEFI boot-services handle database for a set of protocols and
//! prints whether each one is present:
//!
//!   1. EFI_RNG_PROTOCOL            -> also dumps the supported RNG algorithms
//!   2. EDKII_WIFI_PROFILE_SYNC_PROTOCOL (EDK2 NetworkPkg, custom GUID)
//!   3. WIFI_MGR_NETWORK_PROFILE    -> NOT a protocol (see note below)

mod cpu;

use log::info;
use uefi::boot::{self, SearchType};
use uefi::prelude::*;
use uefi::proto::rng::{Rng, RngAlgorithmType};
use uefi::{guid, Guid, Identify};

/// `gEdkiiWiFiProfileSyncProtocolGuid` as defined in EDK2 `NetworkPkg/NetworkPkg.dec`.
const WIFI_PROFILE_SYNC_PROTOCOL_GUID: Guid = guid!("399a2b8a-c267-44aa-9ab4-30588cd22dcc");

#[entry]
fn main() -> Status {
    // Sets up the logger, allocator and panic handler backed by the firmware.
    uefi::helpers::init().unwrap();

    info!("================================================");
    info!(" UEFI Protocol Lister");
    info!("================================================");

    info!("[1] EFI_RNG_PROTOCOL & rng info");
    dump_rng();

    info!("[2] EDKII_WIFI_PROFILE_SYNC_PROTOCOL");
    check_by_guid(
        "EDKII_WIFI_PROFILE_SYNC_PROTOCOL",
        &WIFI_PROFILE_SYNC_PROTOCOL_GUID,
    );

    info!("[3] CPU control registers (SSE/XMM)");
    cpu::report_control_bits();

    info!("================================================");
    info!(" Done.");
    info!("================================================");

    Status::SUCCESS
}

/// Count how many handles in the database expose the protocol identified by `guid`.
/// Returns 0 when the protocol is not present (NOT_FOUND) or on any error.
fn count_handles(guid: &Guid) -> usize {
    match boot::locate_handle_buffer(SearchType::ByProtocol(guid)) {
        Ok(handles) => handles.len(),
        Err(_) => 0,
    }
}

/// Generic presence check for a protocol we only know by GUID.
fn check_by_guid(name: &str, guid: &Guid) {
    let n = count_handles(guid);
    if n > 0 {
        info!("  [FOUND]  {name} present on {n} handle(s)");
    } else {
        info!("  [ABSENT] {name} not found");
    }
    info!("           GUID: {guid}");
}

/// Detect EFI_RNG_PROTOCOL and, if present, list its supported algorithms.
fn dump_rng() {
    let handle = match boot::get_handle_for_protocol::<Rng>() {
        Ok(handle) => handle,
        Err(_) => {
            info!("  [ABSENT] EFI_RNG_PROTOCOL not found");
            info!("           GUID: {}", Rng::GUID);
            return;
        }
    };

    let count = count_handles(&Rng::GUID);
    info!("  [FOUND]  EFI_RNG_PROTOCOL present on {count} handle(s)");
    info!("           GUID: {}", Rng::GUID);

    let mut rng = match boot::open_protocol_exclusive::<Rng>(handle) {
        Ok(rng) => rng,
        Err(e) => {
            info!("           (could not open protocol: {:?})", e.status());
            return;
        }
    };

    // Query the list of supported algorithms. 16 slots is plenty in practice.
    let mut list = [RngAlgorithmType::EMPTY_ALGORITHM; 16];
    match rng.get_info(&mut list) {
        Ok(algorithms) => {
            info!("           Supported RNG algorithms ({}):", algorithms.len());
            for algo in algorithms {
                info!("             - {} [{}]", algorithm_name(algo), algo.0);
            }
        }
        Err(e) => {
            // If the buffer were too small the status would be BUFFER_TOO_SMALL
            // and e.data() would carry the required count.
            info!("           get_info failed: {:?}", e.status());
        }
    }
}

/// Human-readable name for the well-known RNG algorithm GUIDs.
fn algorithm_name(algo: &RngAlgorithmType) -> &'static str {
    if *algo == RngAlgorithmType::ALGORITHM_RAW {
        "EFI_RNG_ALGORITHM_RAW"
    } else if *algo == RngAlgorithmType::ALGORITHM_SP800_90_HASH_256 {
        "EFI_RNG_ALGORITHM_SP800_90_HASH_256"
    } else if *algo == RngAlgorithmType::ALGORITHM_SP800_90_HMAC_256 {
        "EFI_RNG_ALGORITHM_SP800_90_HMAC_256"
    } else if *algo == RngAlgorithmType::ALGORITHM_SP800_90_CTR_256 {
        "EFI_RNG_ALGORITHM_SP800_90_CTR_256"
    } else if *algo == RngAlgorithmType::ALGORITHM_X9_31_3DES {
        "EFI_RNG_ALGORITHM_X9_31_3DES"
    } else if *algo == RngAlgorithmType::ALGORITHM_X9_31_AES {
        "EFI_RNG_ALGORITHM_X9_31_AES"
    } else {
        "Unknown / vendor-specific algorithm"
    }
}
