use std::collections::{BTreeMap, HashSet};
use std::slice;

/// Returns engine ABI version (110 = v1.1.0 with daily session bucketing).
#[no_mangle]
pub extern "C" fn mm_engine_version() -> u32 {
    110
}

/// Allocates a zeroed `i64` buffer of `len` elements for FFI callers.
#[no_mangle]
pub extern "C" fn mm_alloc_i64(len: usize) -> *mut i64 {
    if len == 0 {
        return std::ptr::null_mut();
    }
    let mut v = vec![0i64; len];
    let ptr = v.as_mut_ptr();
    std::mem::forget(v);
    ptr
}

/// Frees an `i64` buffer previously allocated by `mm_alloc_i64`.
#[no_mangle]
pub unsafe extern "C" fn mm_free_i64(ptr: *mut i64, len: usize) {
    if !ptr.is_null() && len > 0 {
        let _ = Vec::from_raw_parts(ptr, len, len);
    }
}

/// Allocates a zeroed `u8` buffer of `len` bytes for FFI callers.
#[no_mangle]
pub extern "C" fn mm_alloc_u8(len: usize) -> *mut u8 {
    if len == 0 {
        return std::ptr::null_mut();
    }
    let mut v = vec![0u8; len];
    let ptr = v.as_mut_ptr();
    std::mem::forget(v);
    ptr
}

/// Frees a `u8` buffer previously allocated by `mm_alloc_u8`.
#[no_mangle]
pub unsafe extern "C" fn mm_free_u8(ptr: *mut u8, len: usize) {
    if !ptr.is_null() && len > 0 {
        let _ = Vec::from_raw_parts(ptr, len, len);
    }
}

/// Ultra-fast O(N) aggregation of session bytes within [start_epoch, end_epoch] (inclusive).
/// Pass start_epoch < 0 or end_epoch < 0 to leave that bound open.
#[no_mangle]
pub unsafe extern "C" fn mm_aggregate_period_bytes(
    day_epochs: *const i64,
    bytes_in: *const i64,
    bytes_out: *const i64,
    len: usize,
    start_epoch: i64,
    end_epoch: i64,
) -> i64 {
    if day_epochs.is_null() || bytes_in.is_null() || bytes_out.is_null() || len == 0 {
        return 0;
    }
    let days = slice::from_raw_parts(day_epochs, len);
    let ins = slice::from_raw_parts(bytes_in, len);
    let outs = slice::from_raw_parts(bytes_out, len);

    let mut total: i64 = 0;
    for i in 0..len {
        let d = days[i];
        if start_epoch >= 0 && d < start_epoch {
            continue;
        }
        if end_epoch >= 0 && d > end_epoch {
            continue;
        }
        total = total.saturating_add(ins[i].max(0)).saturating_add(outs[i].max(0));
    }
    total
}

/// Ultra-fast O(N) aggregation of card counts and revenue (in integer cents/fils)
/// across `[start_epoch, end_epoch]`, skipping approximate-date rows unless `include_approx != 0`.
#[no_mangle]
pub unsafe extern "C" fn mm_aggregate_period_sales(
    first_seen_epochs: *const i64,
    prices_cents: *const i64,
    is_approx_flags: *const u8,
    len: usize,
    start_epoch: i64,
    end_epoch: i64,
    include_approx: u8,
    out_cards_count: *mut i64,
    out_revenue_cents: *mut i64,
) {
    if !out_cards_count.is_null() {
        *out_cards_count = 0;
    }
    if !out_revenue_cents.is_null() {
        *out_revenue_cents = 0;
    }
    if first_seen_epochs.is_null()
        || prices_cents.is_null()
        || is_approx_flags.is_null()
        || len == 0
    {
        return;
    }
    let epochs = slice::from_raw_parts(first_seen_epochs, len);
    let prices = slice::from_raw_parts(prices_cents, len);
    let approx = slice::from_raw_parts(is_approx_flags, len);

    let mut count: i64 = 0;
    let mut rev: i64 = 0;
    for i in 0..len {
        if include_approx == 0 && approx[i] != 0 {
            continue;
        }
        let t = epochs[i];
        if start_epoch >= 0 && t < start_epoch {
            continue;
        }
        if end_epoch >= 0 && t > end_epoch {
            continue;
        }
        count += 1;
        rev = rev.saturating_add(prices[i].max(0));
    }

    if !out_cards_count.is_null() {
        *out_cards_count = count;
    }
    if !out_revenue_cents.is_null() {
        *out_revenue_cents = rev;
    }
}

/// Fast SplitMix64 PRNG for zero-allocation bulk voucher code generation.
#[inline(always)]
fn splitmix64(state: &mut u64) -> u64 {
    *state = state.wrapping_add(0x9E37_79B9_7F4A_7C15);
    let mut z = *state;
    z = (z ^ (z >> 30)).wrapping_mul(0xBF58_476D_1CE4_E5B9);
    z = (z ^ (z >> 27)).wrapping_mul(0x94D0_49BB_1331_11EB);
    z ^ (z >> 31)
}

/// Generates `count` unique fixed-length codes from `charset` into `out_buf` separated by `\n`.
/// Returns total bytes written, or 0 if buffer capacity is insufficient.
#[no_mangle]
pub unsafe extern "C" fn mm_generate_unique_codes(
    seed: u64,
    count: usize,
    code_len: usize,
    charset_ptr: *const u8,
    charset_len: usize,
    out_buf: *mut u8,
    out_cap: usize,
) -> usize {
    if charset_ptr.is_null()
        || out_buf.is_null()
        || count == 0
        || code_len == 0
        || charset_len == 0
    {
        return 0;
    }
    let needed = count.saturating_mul(code_len + 1);
    if out_cap < needed {
        return 0;
    }

    let charset = slice::from_raw_parts(charset_ptr, charset_len);
    let out = slice::from_raw_parts_mut(out_buf, out_cap);
    let mut rng_state = if seed == 0 { 0xCAFE_BABE_DEAD_BEEF } else { seed };
    let mut seen: HashSet<Vec<u8>> = HashSet::with_capacity(count);
    let mut cursor = 0usize;
    let mut attempts = 0usize;
    let max_attempts = count.saturating_mul(16).max(1024);

    let mut code = vec![0u8; code_len];
    while seen.len() < count && attempts < max_attempts {
        attempts += 1;
        for byte in &mut code {
            let idx = (splitmix64(&mut rng_state) as usize) % charset_len;
            *byte = charset[idx];
        }
        if seen.insert(code.clone()) {
            out[cursor..cursor + code_len].copy_from_slice(&code);
            cursor += code_len;
            out[cursor] = b'\n';
            cursor += 1;
        }
    }

    cursor
}

/// Aggregates arbitrary `(day_epoch, dl_bytes, ul_bytes)` session rows into sorted
/// unique calendar-day totals (`out_days`, `out_totals`) in native Rust.
/// Returns the number of unique days written (up to `out_cap`).
#[no_mangle]
pub unsafe extern "C" fn mm_bucket_sessions_by_day(
    day_epochs: *const i64,
    dl_bytes: *const i64,
    ul_bytes: *const i64,
    len: usize,
    out_days: *mut i64,
    out_totals: *mut i64,
    out_cap: usize,
) -> usize {
    if day_epochs.is_null()
        || dl_bytes.is_null()
        || ul_bytes.is_null()
        || out_days.is_null()
        || out_totals.is_null()
        || len == 0
        || out_cap == 0
    {
        return 0;
    }

    let days = slice::from_raw_parts(day_epochs, len);
    let dls = slice::from_raw_parts(dl_bytes, len);
    let uls = slice::from_raw_parts(ul_bytes, len);

    let mut buckets: BTreeMap<i64, i64> = BTreeMap::new();
    for i in 0..len {
        let sum = dls[i].max(0).saturating_add(uls[i].max(0));
        if sum == 0 {
            continue;
        }
        let entry = buckets.entry(days[i]).or_insert(0);
        *entry = entry.saturating_add(sum);
    }

    let out_d = slice::from_raw_parts_mut(out_days, out_cap);
    let out_t = slice::from_raw_parts_mut(out_totals, out_cap);
    let mut written = 0usize;
    for (day, total) in buckets {
        if written >= out_cap {
            break;
        }
        out_d[written] = day;
        out_t[written] = total;
        written += 1;
    }
    written
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn test_period_bytes_and_bucketing() {
        let days = [1000i64, 2000, 1000, 3000];
        let dl = [100i64, 250, 50, 400];
        let ul = [20i64, 50, 10, 100];

        unsafe {
            let total = mm_aggregate_period_bytes(
                days.as_ptr(),
                dl.as_ptr(),
                ul.as_ptr(),
                days.len(),
                1000,
                2000,
            );
            assert_eq!(total, 480);

            let mut out_d = [0i64; 4];
            let mut out_t = [0i64; 4];
            let n = mm_bucket_sessions_by_day(
                days.as_ptr(),
                dl.as_ptr(),
                ul.as_ptr(),
                days.len(),
                out_d.as_mut_ptr(),
                out_t.as_mut_ptr(),
                4,
            );
            assert_eq!(n, 3);
            assert_eq!(out_d[..3], [1000, 2000, 3000]);
            assert_eq!(out_t[..3], [180, 300, 500]);
        }
    }

    #[test]
    fn test_unique_code_generation() {
        let charset = b"0123456789";
        let mut out = vec![0u8; 50 * 9];
        unsafe {
            let written = mm_generate_unique_codes(
                123456,
                50,
                8,
                charset.as_ptr(),
                charset.len(),
                out.as_mut_ptr(),
                out.len(),
            );
            assert_eq!(written, 50 * 9);
            let text = std::str::from_utf8(&out[..written]).unwrap();
            let codes: HashSet<&str> = text.lines().collect();
            assert_eq!(codes.len(), 50);
        }
    }
}
