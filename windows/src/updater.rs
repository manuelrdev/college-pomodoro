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

fn agent() -> ureq::Agent {
    ureq::AgentBuilder::new().timeout(std::time::Duration::from_secs(60)).user_agent(UA).build()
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
    let resp = agent().get(url).call().map_err(|e| format!("Download failed: {e}"))?;
    let mut buf = Vec::new();
    resp.into_reader().take(512 * 1024 * 1024).read_to_end(&mut buf).map_err(|e| format!("Download failed: {e}"))?;
    Ok(buf)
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
pub fn install_windows(rel: &Release) -> Result<(), String> {
    let bytes = download(&rel.asset_url)?;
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
    #[test]
    fn versions() {
        assert!(super::is_newer("v1.0.1", "1.0.0"));
        assert!(super::is_newer("1.10.0", "1.9.9"));
        assert!(!super::is_newer("v1.0.0", "1.0.0"));
        assert!(!super::is_newer("v0.9.0", "1.0.0"));
    }
}
