//! Minimal x86_64 control-register reporting for the SSE/XMM bits.
//!
//! A UEFI application runs in ring 0, so reading CR0/CR4 is allowed.

use core::arch::asm;
use log::info;

const CR0_MP: u64 = 1 << 1; // Monitor Coprocessor
const CR0_EM: u64 = 1 << 2; // Emulation
const CR4_OSFXSR: u64 = 1 << 9; // OS support for FXSAVE/FXRSTOR
const CR4_OSXMMEXCPT: u64 = 1 << 10; // OS support for unmasked SIMD FP exceptions

#[inline]
fn read_cr0() -> u64 {
    let value: u64;
    // SAFETY: reading CR0 is a privileged but side-effect-free instruction and
    // we run in ring 0 under UEFI boot services.
    unsafe {
        asm!("mov {}, cr0", out(reg) value, options(nomem, nostack, preserves_flags));
    }
    value
}

#[inline]
fn read_cr4() -> u64 {
    let value: u64;
    // SAFETY: as above, reading CR4 is side-effect free.
    unsafe {
        asm!("mov {}, cr4", out(reg) value, options(nomem, nostack, preserves_flags));
    }
    value
}

#[inline]
fn bit(value: u64, mask: u64) -> u8 {
    u8::from(value & mask != 0)
}

/// Log the SSE/XMM-relevant CR0/CR4 control bits in a parseable form.
pub fn report_control_bits() {
    let cr0 = read_cr0();
    let cr4 = read_cr4();
    info!(
        "cpu: CR0.MP[1]={} CR0.EM[2]={} CR4.OSFXSR[9]={} CR4.OSXMMEXCPT[10]={}",
        bit(cr0, CR0_MP),
        bit(cr0, CR0_EM),
        bit(cr4, CR4_OSFXSR),
        bit(cr4, CR4_OSXMMEXCPT),
    );
}
