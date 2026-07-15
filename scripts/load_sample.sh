#!/usr/bin/env bash
#
# load_sample.sh <sample-dir>
#
# Parses a captured sample directory and appends (or replaces) one row in
# RESULT.md describing that PC.
#
# Expected files in the sample directory:
#   smbios.txt  - UEFI Shell `smbiosview` output (SMBIOS type 0/1/4)
#   info.txt    - output of the uefi-protocol-lister app (for EFI_RNG_PROTOCOL)
#   dh-v.txt    - `dh -v` handle dump (not required by this parser)
#
# Both text files are typically UTF-16 (as saved by the UEFI Shell); this
# script decodes them transparently.
set -euo pipefail

SAMPLE_DIR="${1:?usage: load_sample.sh <sample-dir>}"
SAMPLE_DIR="${SAMPLE_DIR%/}"
RESULT="${RESULT:-RESULT.md}"

if [ ! -d "$SAMPLE_DIR" ]; then
    echo "error: sample directory not found: $SAMPLE_DIR" >&2
    exit 1
fi

SAMPLE_NAME="$(basename "$SAMPLE_DIR")"
SMBIOS_FILE="$SAMPLE_DIR/smbios.txt"
INFO_FILE="$SAMPLE_DIR/info.txt"

# Emit a file as UTF-8 with CRs stripped, auto-decoding UTF-16 captures.
decode() {
    [ -f "$1" ] || return 0
    if file -b "$1" | grep -q 'UTF-16'; then
        iconv -f UTF-16 -t UTF-8 "$1"
    else
        cat "$1"
    fi | tr -d '\r'
}

# --- SMBIOS fields (type 0 = BIOS, type 1 = System, type 4 = Processor) ------
# Scope each label to its structure type and keep only the first occurrence,
# since smbiosview output can contain the structures more than once.
read_smbios() {
    decode "$SMBIOS_FILE" | awk '
        function val(line,   s) {
            s = line
            sub(/^[^:]*:[ \t]*/, "", s)   # drop "Label:" prefix
            gsub(/[ \t]+$/, "", s)        # trim trailing whitespace
            return s
        }
        /^Type=[0-9]+, Handle=/ {
            t = $0; sub(/^Type=/, "", t); sub(/,.*/, "", t); curtype = t; next
        }
        curtype == 0 && /^Vendor:/       && bvendor == "" { bvendor = val($0) }
        curtype == 0 && /^BiosVersion:/  && bversion == "" { bversion = val($0) }
        curtype == 1 && /^Manufacturer:/ && man == ""  { man = val($0) }
        curtype == 1 && /^ProductName:/  && prod == "" { prod = val($0) }
        curtype == 1 && /^Version:/      && ver == ""  { ver = val($0) }
        curtype == 1 && /^SKUNumber:/    && sku == ""  { sku = val($0) }
        curtype == 4 && /^ProcessorVersion:/ && pver == "" { pver = val($0) }
        END {
            # Tab-separated so callers can split reliably.
            printf "%s\t%s\t%s\t%s\t%s\t%s\t%s\n", man, prod, ver, sku, pver, bvendor, bversion
        }
    '
}

# The app output (info.txt) carries both the RNG result and the CR0/CR4 bits.
INFO_TEXT="$(decode "$INFO_FILE")"

# --- EFI_RNG_PROTOCOL presence from the app output ---------------------------
read_rng() {
    if grep -q 'EFI_RNG_PROTOCOL present' <<<"$INFO_TEXT"; then
        echo "Yes"
    elif grep -q 'ABSENT.*EFI_RNG_PROTOCOL' <<<"$INFO_TEXT"; then
        echo "No"
    else
        echo "-"
    fi
}

# Extract a single control-register bit (0/1) printed by cpu::report_control_bits.
# The argument is an ERE-escaped key, e.g. 'CR0\.MP\[1\]'. Empty if absent.
read_bit() {
    local match
    match="$(grep -oE "$1=[01]" <<<"$INFO_TEXT" | head -1 || true)"
    printf '%s' "${match##*=}"
}

IFS=$'\t' read -r MAN PROD VER SKU PVER BVENDOR BVERSION < <(read_smbios)
RNG="$(read_rng)"
CR0_MP="$(read_bit 'CR0\.MP\[1\]')"
CR0_EM="$(read_bit 'CR0\.EM\[2\]')"
CR4_OSFXSR="$(read_bit 'CR4\.OSFXSR\[9\]')"
CR4_OSXMMEXCPT="$(read_bit 'CR4\.OSXMMEXCPT\[10\]')"

# Blank -> "-", and escape any pipe so the Markdown table stays intact.
cell() {
    local v="${1:-}"
    v="${v//|/\\|}"
    [ -n "$v" ] && printf '%s' "$v" || printf '%s' "-"
}

ROW="| $(cell "$SAMPLE_NAME") | $(cell "$MAN") | $(cell "$PROD") | $(cell "$VER") | $(cell "$SKU") | $(cell "$PVER") | $(cell "$BVENDOR") | $(cell "$BVERSION") | $(cell "$RNG") | $(cell "$CR0_MP") | $(cell "$CR0_EM") | $(cell "$CR4_OSFXSR") | $(cell "$CR4_OSXMMEXCPT") |"

HEADER='| sample | Manufacturer | ProductName | Version | SKUNumber | ProcessorVersion | BiosVendor | BiosVersion | EFI_RNG_PROTOCOL | CR0.MP[1] | CR0.EM[2] | CR4.OSFXSR[9] | CR4.OSXMMEXCPT[10] |'
DIVIDER='|--------|--------------|-------------|---------|-----------|------------------|------------|-------------|------------------|-----------|-----------|---------------|--------------------|'

# Create RESULT.md with a header the first time.
if [ ! -f "$RESULT" ]; then
    {
        echo '# UEFI Probe Results'
        echo
        echo "$HEADER"
        echo "$DIVIDER"
    } >"$RESULT"
fi

# Replace an existing row for this sample, otherwise append.
if grep -qE "^\| $SAMPLE_NAME \|" "$RESULT"; then
    tmp="$(mktemp)"
    grep -vE "^\| $SAMPLE_NAME \|" "$RESULT" >"$tmp"
    mv "$tmp" "$RESULT"
    echo "updated existing row for '$SAMPLE_NAME'"
else
    echo "added new row for '$SAMPLE_NAME'"
fi
printf '%s\n' "$ROW" >>"$RESULT"

echo "-> $RESULT"
printf '%s\n' "$ROW"
