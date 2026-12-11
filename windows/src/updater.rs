//! "Check for update": reads the latest GitHub release of manuelrdev/college-pomodoro,
//! downloads the Windows asset, verifies it against SHA256SUMS.txt and swaps the exe.
use sha2::{Digest, Sha256};
use std::io::Read;

pub const REPO: &str = "manuelrdev/college-pomodoro";
pub const WINDOWS_ASSET: &str = "CollegePomodoro-windows-x64.exe";
pub const MAC_ASSET: &str = "CollegePomodoro-macos.zip";
const UA: &str = "CollegePomodoro-Updater";

#[derive(Clone, Debug)]
pub struct Release {
    pub version: String,
    pub notes: String,
    pub asset_url: String,
    pub sums_url: Option<String>,
}

pub fn parse_version(v: &str) -> Vec<u64> {
    v.trim().trim_start_matches('v').split(['.', '-']).take(3).map(|p| p.parse().unwrap_or(0)).collect()
}

pub fn is_newer(remote: &str, current: &str) -> bool {
    parse_version(remote) > parse_version(current)
}

/// IPv4 addresses first: a network with a broken IPv6 route would otherwise spend the connect time
/// on addresses that never answer.
struct Ipv4First;
impl ureq::Resolver for Ipv4First {
    fn resolve(&self, netloc: &str) -> std::io::Result<Vec<std::net::SocketAddr>> {
        use std::net::ToSocketAddrs;
        let mut addrs: Vec<_> = netloc.to_socket_addrs()?.collect();
        addrs.sort_by_key(|a| !a.is_ipv4());
        Ok(addrs)
    }
}

/// No limit on the whole transfer (the Windows download is ~30 MB and slow Wi-Fi must still work):
/// only on connecting and on the connection going silent.
fn agent() -> ureq::Agent {
    use std::time::Duration;
    ureq::AgentBuilder::new()
        .timeout_connect(Duration::from_secs(15))
        .timeout_read(Duration::from_secs(30))
        .timeout_write(Duration::from_secs(30))
        .resolver(Ipv4First)
        .user_agent(UA)
        .build()
}

/// Ok(Some) when a newer release with the asset exists, Ok(None) when up to date.
pub fn check(current: &str, asset: &str) -> Result<Option<Release>, String> {
    let url = format!("https://api.github.com/repos/{REPO}/releases/latest");
    let resp = agent()
        .get(&url)
        .set("Accept", "application/vnd.github+json")
        .call()
        .map_err(|e| match e {
            ureq::Error::Status(404, _) => "No releases have been published yet.".to_string(),
            e => format!("Could not reach GitHub: {e}"),
        })?;
    let v: serde_json::Value = resp.into_json().map_err(|e| e.to_string())?;
    let tag = v["tag_name"].as_str().unwrap_or("").to_string();
    if !is_newer(&tag, current) {
        return Ok(None);
    }
    let assets = v["assets"].as_array().cloned().unwrap_or_default();
    let find = |name: &str| assets.iter().find(|a| a["name"] == name).and_then(|a| a["browser_download_url"].as_str()).map(String::from);
    let asset_url = find(asset).ok_or(format!("Release {tag} has no {asset} download yet. Try again in a few minutes."))?;
    Ok(Some(Release {
        version: tag.trim_start_matches('v').to_string(),
        notes: v["body"].as_str().unwrap_or("").to_string(),
        asset_url,
        sums_url: find("SHA256SUMS.txt"),
    }))
}

pub fn download(url: &str) -> Result<Vec<u8>, String> {
    download_with(url, &mut |_, _| {})
}

/// Download with up to 3 attempts; a dropped connection continues where it stopped (HTTP Range).
/// `progress(bytes_so_far, total)` is called as data arrives.
pub fn download_with(url: &str, progress: &mut dyn FnMut(u64, Option<u64>)) -> Result<Vec<u8>, String> {
    const LIMIT: u64 = 512 * 1024 * 1024;
    let agent = agent();
    let mut buf: Vec<u8> = Vec::new();
    let mut last = String::new();
    for attempt in 0..3 {
        if attempt > 0 {
            std::thread::sleep(std::time::Duration::from_secs(2 * attempt as u64));
        }
        let mut req = agent.get(url);
        if !buf.is_empty() {
            req = req.set("Range", &format!("bytes={}-", buf.len()));
        }
        let resp = match req.call() {
            Ok(r) => r,
            Err(e) => { last = e.to_string(); continue; }
        };
        // The server ignored the Range request: start over with the full file.
        if !buf.is_empty() && resp.status() != 206 {
            buf.clear();
        }
        let total = resp.header("Content-Length").and_then(|v| v.parse::<u64>().ok()).map(|n| n + buf.len() as u64);
        let mut reader = resp.into_reader().take(LIMIT);
        let mut chunk = vec![0u8; 64 * 1024];
        let result = loop {
            match reader.read(&mut chunk) {
                Ok(0) => break Ok(()),
                Ok(n) => {
                    buf.extend_from_slice(&chunk[..n]);
                    progress(buf.len() as u64, total);
                }
                Err(e) if e.kind() == std::io::ErrorKind::Interrupted => {}
                Err(e) => break Err(e),
            }
        };
        match result {
            Ok(()) if total.map_or(true, |t| buf.len() as u64 >= t) => return Ok(buf),
            Ok(()) => last = "the connection closed early".into(),
            Err(e) => last = e.to_string(),
        }
    }
    Err(format!("Download failed after 3 tries ({last}). Check the internet connection and try again, \
        or download {WINDOWS_ASSET} from https://github.com/{REPO}/releases/latest"))
}

/// Verify `bytes` against the line for `name` in SHA256SUMS.txt (if the release has one).
pub fn verify(rel: &Release, name: &str, bytes: &[u8]) -> Result<(), String> {
    let Some(url) = &rel.sums_url else { return Ok(()) };
    let sums = String::from_utf8(download(url)?).unwrap_or_default();
    let expected = sums
        .lines()
        .find(|l| l.trim_end().ends_with(name))
        .and_then(|l| l.split_whitespace().next())
        .ok_or(format!("SHA256SUMS.txt has no entry for {name}"))?;
    let got = hex::encode(Sha256::digest(bytes));
    if !got.eq_ignore_ascii_case(expected) {
        return Err("The download did not match its published checksum; nothing was changed.".into());
    }
    Ok(())
}

/// Windows: replace the running exe (rename-then-move works while it runs), start
/// the new version and return so the caller can exit. Data in %APPDATA% is untouched.
pub fn install_windows(rel: &Release, progress: &mut dyn FnMut(u64, Option<u64>)) -> Result<(), String> {
    let bytes = download_with(&rel.asset_url, progress)?;
    verify(rel, WINDOWS_ASSET, &bytes)?;
    let exe = std::env::current_exe().map_err(|e| e.to_string())?;
    let dir = exe.parent().ok_or("no exe folder")?;
    let new = dir.join("college-pomodoro.new.exe");
    let old = dir.join("college-pomodoro.old.exe");
    std::fs::write(&new, &bytes).map_err(|e| format!("Cannot write the update next to the app ({}): {e}", dir.display()))?;
    let _ = std::fs::remove_file(&old);
    std::fs::rename(&exe, &old).map_err(|e| format!("Cannot move the old version aside: {e}"))?;
    if let Err(e) = std::fs::rename(&new, &exe) {
        let _ = std::fs::rename(&old, &exe); // roll back
        return Err(format!("Cannot install the new version: {e}"));
    }
    std::process::Command::new(&exe).spawn().map_err(|e| format!("Installed, but could not restart: {e}"))?;
    Ok(())
}

/// Remove the previous version left behind by an update (it was running at the time).
pub fn cleanup_old() {
    if let Ok(exe) = std::env::current_exe() {
        if let Some(dir) = exe.parent() {
            let _ = std::fs::remove_file(dir.join("college-pomodoro.old.exe"));
        }
    }
}

#[cfg(test)]
mod tests {
    /// Network test: `cargo test --lib -- --ignored real_download`
    #[test]
    #[ignore]
    fn real_download() {
        let base = format!("https://github.com/{}/releases/download/v1.8.0/", super::REPO);
        let rel = super::Release { version: "1.8.0".into(), notes: String::new(),
            asset_url: format!("{base}{}", super::WINDOWS_ASSET), sums_url: Some(format!("{base}SHA256SUMS.txt")) };
        let bytes = super::download(&rel.asset_url).unwrap();
        super::verify(&rel, super::WINDOWS_ASSET, &bytes).unwrap();
        assert!(bytes.len() > 1_000_000);
    }

    #[test]
    fn versions() {
        assert!(super::is_newer("v1.0.1", "1.0.0"));
        assert!(super::is_newer("1.10.0", "1.9.9"));
        assert!(!super::is_newer("v1.0.0", "1.0.0"));
        assert!(!super::is_newer("v0.9.0", "1.0.0"));
    }
}
