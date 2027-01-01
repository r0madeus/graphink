use std::io::Read;

use anyhow::{bail, Result};
use flate2::read::GzDecoder;

const MAX_DECODED_BYTES: u64 = 512 * 1024 * 1024;

/// Decodes a gzip stream with a bounded output size.
pub fn decode_gzip_bytes(bytes: &[u8]) -> Result<Vec<u8>> {
    if bytes.is_empty() {
        bail!("Empty gzip payload");
    }
    let mut out = Vec::new();
    GzDecoder::new(bytes)
        .take(MAX_DECODED_BYTES.saturating_add(1))
        .read_to_end(&mut out)
        .map_err(|err| anyhow::anyhow!("Invalid gzip payload: {err}"))?;
    if out.len() as u64 > MAX_DECODED_BYTES {
        bail!("Gzip payload exceeds maximum decoded size limit");
    }
    Ok(out)
}

#[cfg(test)]
mod tests {
    use super::*;
    use flate2::write::GzEncoder;
    use flate2::Compression;
    use std::io::Write;

    #[test]
    fn decodes_valid_gzip_and_rejects_corrupt_payloads() {
        let mut encoder = GzEncoder::new(Vec::new(), Compression::default());
        encoder.write_all(b"{\"a\":1}").unwrap();
        let compressed = encoder.finish().unwrap();
        assert_eq!(decode_gzip_bytes(&compressed).unwrap(), b"{\"a\":1}");
        assert!(decode_gzip_bytes(b"not-gzip").is_err());
        assert!(decode_gzip_bytes(&[]).is_err());
    }
}
